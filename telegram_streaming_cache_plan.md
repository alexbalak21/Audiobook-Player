# Technical Plan: Server-Side Telegram Streaming & 1 GB Sliding-Window Cache

## 1. Overview & Architecture
This plan defines the **Backend Streaming & Smart Cache Engine** integrated into your **Backend REST API (`audiobook-sync-api`)**. It allows your **Standalone Web App** (and optionally your mobile apps) to stream audiobooks directly from your private Telegram Group while respecting your server's strict **1 GB total storage limit**.

### Core Design Principles
* **Zero Frontend Telegram Logic:** The Web App simply points a standard HTML5 `<audio>` player at your backend streaming endpoint (`GET /api/v1/stream/{chapter_id}`). All Telegram authentication, TDLib sessions, and byte-range buffering happen strictly on the backend.
* **Never Download Whole Books on Server:** Instead of downloading a full 900 MB `.m4b` file or 30 `.mp3` parts at once, the backend maintains an intelligent **Sliding Window** around your current playback timestamp.
* **Strict 850 MB Hard Storage Cap:** Automatically evicts old chunks/chapters using a **Least Recently Used (LRU)** policy so your 1 GB host quota is never exceeded (leaving 150 MB headroom for your SQL database, logs, and OS).

---

## 2. System Data Flow

```text
+-----------------------+       HTTP 206 Range Request       +---------------------------------------+
|  Standalone Web App   | ---------------------------------> |      Backend REST API & Streamer      |
|  (HTML5 <audio> Tag)  | <--------------------------------- |  GET /api/v1/stream/{chapter_id}      |
+-----------------------+       Audio Byte Stream            +-------------------+-------------------+
                                                                                 |
                                                       1. Check Local Cache      | 2. Cache Miss / Prefetch
                                                          (/cache/tg_files/)     |
                                                                                 v
                                                             +---------------------------------------+
                                                             |   1 GB Sliding-Window Cache Manager   |
                                                             |  • Hard Limit: 850 MB (LRU Eviction)  |
                                                             |  • Multi-file: Active + Next Chapter  |
                                                             |  • Single .m4b: 25 MB Byte Chunks     |
                                                             +-------------------+-------------------+
                                                                                 |
                                                       TDLib downloadFile        |
                                                       (offset, limit, priority) |
                                                                                 v
                                                             +---------------------------------------+
                                                             |      Telegram Group (TDLib)           |
                                                             |  Up to 2 GB / 4 GB files in Cloud     |
                                                             +---------------------------------------+
```

---

## 3. The "Sliding Window" Caching Strategy

Because your audiobooks come in two formats (multi-file `.mp3`/`.m4a` folders vs. single large `.m4b` files), the cache manager handles both dynamically:

### Strategy A: Multi-File Books (e.g., 25 `.mp3` files @ ~30 MB each)
When the user starts playing **Chapter `N`**:
1. **Immediate Priority (`priority = 32`):** Ensure Chapter `N` is downloaded to `/cache/tg_files/{remote_file_id}.mp3`.
2. **Background Prefetch (`priority = 16`):** Immediately queue Chapter `N + 1` in the background so chapter transitions are instant and gapless.
3. **Retention Window:** Keep `[Chapter N - 1, Chapter N, Chapter N + 1]` on disk (`~90 MB` total).
4. **Auto-Purge:** When the user advances to Chapter `N + 1`, mark Chapter `N - 1` as eligible for immediate LRU eviction and begin prefetching Chapter `N + 2`.

### Strategy B: Single Large `.m4b` Files (e.g., 700 MB – 1.8 GB)
Downloading an entire 1.5 GB `.m4b` file would exceed your 1 GB server quota. Instead, use **TDLib Partial Byte-Range Downloading**:
* TDLib's `downloadFile(file_id, priority, offset, limit, synchronous)` accepts exact byte `offset` and `limit` parameters.
* **Chunk Size:** Divide large files into **20 MB chunks** (`20 * 1024 * 1024` bytes).
* **Playback Window:**
  * When the browser requests byte `offset = 105,000,000` (e.g., user scrubs to Chapter 8 at minute 42), the backend calculates the active chunk (`Chunk #5: 100 MB -> 120 MB`) and instructs TDLib to download only that 20 MB slice (`priority = 32`).
  * Simultaneously, the backend queues **Chunk #6 (`120 MB -> 140 MB`)** at `priority = 16`.
  * Total disk footprint for an entire 1.8 GB audiobook stays under **60 MB** (3 chunks).

---

## 4. HTTP 206 Partial Content Streaming Endpoint

HTML5 `<audio>` elements rely on HTTP `Range` headers (`Range: bytes=1048576-`) to seek smoothly through long audiobooks without downloading from byte 0.

### Endpoint Specification: `GET /api/v1/stream/{chapter_id}`
* **Headers Required:** `Authorization: Bearer <jwt_token>` (or short-lived signed URL token `?token=...` so native HTML5 `<audio src="...">` tags can authenticate cleanly without custom XHR headers).
* **Execution Steps:**
  1. Look up `chapter_id` in the backend database to get `telegram_file_id`, `file_size_bytes`, and `mime_type` (`audio/mpeg` or `audio/mp4`).
  2. Parse incoming `Range` header (`start_byte` to `end_byte`). If omitted, default to `start_byte = 0`.
  3. Update `last_accessed_at = NOW()` for this file/chunk in the cache tracker.
  4. **Check Local Disk Cache:**
     * If `[start_byte .. start_byte + buffer_size]` is already downloaded on disk, immediately respond with **`HTTP 206 Partial Content`**, `Accept-Ranges: bytes`, `Content-Range: bytes {start}-{end}/{total_size}`, and pipe the file stream.
     * If not yet cached, trigger `tdlib.downloadFile(file_id, priority: 32, offset: start_byte, limit: CHUNK_SIZE)`, wait asynchronously until the first `512 KB` arrives on disk (typically `< 500ms`), and begin piping the stream while TDLib finishes writing the rest of the chunk.
  5. Trigger the **Background Prefetcher** for `start_byte + CHUNK_SIZE` (or `chapter_index + 1`).

---

## 5. Cache Storage & Eviction Policy (850 MB Hard Cap)

### 5.1 Disk Quota Breakdown (1,000 MB Total Host Storage)
* **Backend Code + SQL Database + Logs:** `~100 MB`
* **Audio Streaming Cache (`/var/app/cache/tg_files/`):** **`850 MB` Hard Cap**
* **Safety Buffer:** `50 MB`

### 5.2 Cache Registry Table (`cache_entries`)
Track cached files and byte ranges in your backend SQL database so cleanup is instantaneous:

```sql
CREATE TABLE cache_entries (
    id INT AUTO_INCREMENT PRIMARY KEY,
    telegram_file_id VARCHAR(255) NOT NULL,
    chunk_offset BIGINT NOT NULL DEFAULT 0,
    chunk_length BIGINT NOT NULL,
    local_path VARCHAR(512) NOT NULL,
    is_pinned BOOLEAN NOT NULL DEFAULT FALSE,  -- TRUE for currently playing chunk
    last_accessed_at DATETIME NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY unique_file_chunk (telegram_file_id, chunk_offset)
);
```

### 5.3 LRU Eviction Algorithm (Runs Before Every New Download)
```text
FUNCTION ensure_cache_space(required_bytes):
    current_usage = SELECT SUM(chunk_length) FROM cache_entries
    WHILE (current_usage + required_bytes) > 850 MB:
        victim = SELECT * FROM cache_entries
                 WHERE is_pinned = FALSE
                 ORDER BY last_accessed_at ASC
                 LIMIT 1
        IF victim IS NULL:
            BREAK // All active chunks are pinned
        DELETE file at victim.local_path
        CALL tdlib.deleteFile(victim.local_tdlib_file_id) // Purge TDLib internal temp file too!
        DELETE FROM cache_entries WHERE id = victim.id
        current_usage -= victim.chunk_length
```
> **Important TDLib Note:** TDLib maintains its own internal `files/` directory when downloading. Always call TDLib's `deleteFile(file_id)` method alongside deleting your cache entry so TDLib does not double-store files on your 1 GB disk.

---

## 6. Telegram Group Catalog Sync on Backend

Because TDLib runs on your backend server, your backend can also index your Telegram Group automatically and expose the catalog to **both** the Web App and Android Apps:

* **`POST /api/v1/telegram/sync-catalog`:** Triggers TDLib `getForumTopics` + `getChatHistory` on your Telegram Audiobook Group, parses `#BOOK` headers and ASIN/ISBN metadata, and upserts all books and chapters into the backend `user_books` and `book_chapters` tables.
* **Benefit:** When you upload a new audiobook to your Telegram group from your PC, it automatically appears in your **Web App**, **Android Phone**, and **Android Tablet** libraries within seconds.

---

## 7. Implementation Roadmap

### Step 1: TDLib Service & Catalog Indexer on Backend (Days 1–3)
* Configure TDLib (`tdl` for Node.js or `python-telegram` / `pytdlib` for Python) on your backend server with persistent session storage (`~20 MB`).
* Build the `#BOOK` caption & Topic parser to populate `user_books` and `book_chapters` in your backend database.

### Step 2: Sliding-Window Cache & LRU Eviction Worker (Days 4–5)
* Create the `cache_entries` SQL table and `ensure_cache_space()` LRU cleanup worker enforcing the **850 MB** limit.
* Implement TDLib byte-range download wrapper (`download_chunk(remote_file_id, offset, length)`).

### Step 3: HTTP 206 Streaming Endpoint & Signed Stream Tokens (Days 6–7)
* Implement short-lived stream tokens (`GET /api/v1/stream/{chapter_id}?token=...`) so HTML5 `<audio>` players can stream and scrub securely.
* Implement `HTTP 206 Partial Content` byte-range streaming and automatic next-chapter/next-chunk prefetching.

### Step 4: Connect Web App `<audio>` Player (Day 8)
* Point the React Web App's audio engine to `/api/v1/stream/{chapter_id}` whenever a book is not loaded from a local PC folder.
