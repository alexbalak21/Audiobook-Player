# Architecture & Feature Plan: Separate Backend REST API & Standalone Web App (v2)

## 1. System Architecture Overview
This architecture decouples your ecosystem into **three independent components** so each platform uses the best tool for its environment while sharing a unified user account, Telegram catalog, and playback state:

1. **Backend REST API, Auth & Telegram Stream Server (`backend-api`):**
   * Hosted on your free hosting account (with **1 GB storage**).
   * Manages **User Accounts** (registration, login, JWT tokens), **Unified Book Catalog** (synced from Telegram + local devices), and **Multi-Device Playback State** (chapter, millisecond position, speed, bookmarks).
   * Hosts the persistent **TDLib Telegram Client** and an **850 MB Sliding-Window LRU Cache** that streams audio to your Web App via `HTTP 206 Partial Content` range requests—without ever exceeding your 1 GB disk limit.
   * *(Full caching & streaming details are specified in `telegram_streaming_cache_plan.md`.)*
2. **Standalone Web App (`web-player`):**
   * Hosted as a static website on your free host alongside the API (built with **React + TypeScript + Vite + Tailwind CSS**).
   * Lets you listen on your **Windows 10/11 PC** (or any browser) in two ways:
     1. **Primary — Stream from Backend / Telegram:** Plays any book from your Telegram Group directly via `<audio src="/api/v1/stream/{chapter_id}">` with zero local setup.
     2. **Optional — Local PC Folder Playback:** Loads local folders from your PC's hard drive via the browser's **File System Access API** (`window.showDirectoryPicker()`).
   * Automatically syncs playback progress with your Backend REST API in real time.
3. **Mobile App (`mobile-app` — Flutter Android/Tablet):**
   * Plays local folders (SAF) and offline Telegram Group downloads (TDLib), syncing progress to the exact same REST API account.

```text
+-----------------------+       +-----------------------+       +-----------------------+
|   Android Phone /     |       |   Android Tablet      |       |   Windows 10/11 PC    |
|   Flutter App         |       |   Flutter App         |       |   Standalone Web App  |
| (Local + Offline TG)  |       | (Local + Offline TG)  |       | (Stream / Local PC)   |
+-----------+-----------+       +-----------+-----------+       +-----------+-----------+
            |                               |                               |
            +---------------+---------------+---------------+---------------+
                            |  HTTPS JSON Sync + HTTP 206 Stream
                            v
            +-----------------------------------------------+
            |   Backend REST API & Stream Server (1 GB)     |
            |  • User Accounts & JWT Auth                   |
            |  • Cross-Device Book Registry (sync_key)      |
            |  • TDLib Client + 850 MB Sliding-Window Cache |
            +-----------------------+-----------------------+
                                    | TDLib Byte-Range Download
                                    v
            +-----------------------------------------------+
            |        Private Telegram Audiobook Group       |
            |      (Stores 2 GB / 4 GB Audio Files)         |
            +-----------------------------------------------+
```

---

## 2. Backend REST API Specifications (`backend-api`)

Designed to run on free/shared hosting environments (**Node.js + Express/Fastify**, **Python FastAPI**, or **PHP 8+**) backed by **MySQL** or **SQLite**.

### 2.1 Database Schema (Relational SQL)

#### `users` Table
```sql
CREATE TABLE users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    username VARCHAR(100) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);
```

#### `user_books` Table (Catalog & Playback State per User)
```sql
CREATE TABLE user_books (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    sync_key VARCHAR(255) NOT NULL,          -- e.g., "asin:B002V5D16E", "tg:-100123:45", or "hash:..."
    title VARCHAR(255) NOT NULL,
    author VARCHAR(255),
    series VARCHAR(255),
    series_index DOUBLE,
    narrator VARCHAR(255),
    cover_url TEXT,                          -- Audnexus / Open Library URL or cached cover endpoint
    source_type VARCHAR(20) NOT NULL DEFAULT 'telegram', -- 'telegram' or 'local'
    telegram_chat_id BIGINT,
    telegram_topic_id BIGINT,
    telegram_header_msg_id BIGINT,
    total_chapters INT NOT NULL DEFAULT 1,
    total_duration_ms BIGINT NOT NULL DEFAULT 0,
    current_chapter_index INT NOT NULL DEFAULT 0,
    current_position_ms BIGINT NOT NULL DEFAULT 0,
    playback_speed DOUBLE NOT NULL DEFAULT 1.0,
    is_finished BOOLEAN NOT NULL DEFAULT FALSE,
    last_device_name VARCHAR(100),           -- e.g., "Windows Chrome", "Pixel 8", "Galaxy Tab"
    updated_at DATETIME NOT NULL,
    UNIQUE KEY unique_user_book (user_id, sync_key),
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);
```

#### `book_chapters` Table (Chapter & Telegram File Mapping)
```sql
CREATE TABLE book_chapters (
    id INT AUTO_INCREMENT PRIMARY KEY,
    book_id INT NOT NULL,
    chapter_index INT NOT NULL,
    title VARCHAR(255) NOT NULL,
    telegram_file_id VARCHAR(255),           -- Persistent TDLib remote.id
    file_size_bytes BIGINT NOT NULL DEFAULT 0,
    mime_type VARCHAR(50) DEFAULT 'audio/mpeg',
    start_ms BIGINT NOT NULL DEFAULT 0,      -- 0 for multi-file; atom offset for single .m4b
    duration_ms BIGINT NOT NULL DEFAULT 0,
    FOREIGN KEY (book_id) REFERENCES user_books(id) ON DELETE CASCADE
);
```

#### `bookmarks` & `cache_entries` Tables
* **`bookmarks`:** `id`, `user_id`, `sync_key`, `chapter_index`, `position_ms`, `note`, `created_at`
* **`cache_entries`:** Tracks active 20 MB `.m4b` chunks and `.mp3` chapters on the server's 850 MB disk cache (see `telegram_streaming_cache_plan.md`).

---

### 2.2 REST API Endpoints

#### A. Authentication Endpoints
* **`POST /api/v1/auth/register`** — Create account and return JWT `access_token`.
* **`POST /api/v1/auth/login`** — Authenticate and return JWT `access_token`.
* **`GET /api/v1/auth/me`** — Validate session and return user profile.

#### B. Library, Sync & Bookmarks Endpoints *(Requires `Authorization: Bearer <token>`)*
* **`GET /api/v1/books`** — Returns the user's full catalog (Telegram-indexed + synced local books) with chapters and progress.
* **`GET /api/v1/sync?since={iso_timestamp}`** — Delta sync endpoint returning records updated after `since`.
* **`POST /api/v1/sync`** — Upserts playback progress (`sync_key`, `current_chapter_index`, `current_position_ms`, `playback_speed`, `is_finished`, `last_device_name`, `updated_at`) with Last-Write-Wins + 5-second furthest-progress conflict resolution.
* **`GET /api/v1/books/{sync_key}/bookmarks` & `POST /api/v1/books/{sync_key}/bookmarks`** — Sync timestamped bookmarks across devices.

#### C. Telegram Catalog & Audio Streaming Endpoints
* **`POST /api/v1/telegram/sync-catalog`** — Scans your Telegram Group Topics and `#BOOK` headers via TDLib, enriches metadata via Audnexus/Open Library, and populates `user_books` + `book_chapters`.
* **`POST /api/v1/books/{book_id}/stream-token`** — Issues a short-lived signed URL token for HTML5 `<audio>` playback.
* **`GET /api/v1/stream/{chapter_id}?token={stream_token}`** — `HTTP 206 Partial Content` streaming endpoint backed by the **850 MB Sliding-Window TDLib Cache**.

---

## 3. Standalone Web App Specifications (`web-player`)

A dedicated Single Page Application (SPA) built with **React + TypeScript + Vite + Tailwind CSS** that deploys as static files onto your free web host.

### 3.1 Dual Playback Modes on Windows 10/11
1. **Cloud Streaming Mode (Default — Zero Setup):**
   * Log in to your account and immediately see every audiobook from your Telegram Group.
   * Clicking Play requests a stream token and points the HTML5 `<audio>` engine at `GET /api/v1/stream/{chapter_id}`, supporting instant scrubbing across 2-hour `.m4b` files or 30-part `.mp3` books.
2. **Local PC Folder Mode (Optional Offline Fallback):**
   * Click **"Open PC Folder"** (`window.showDirectoryPicker()`) to scan a local Windows directory (`D:\Audiobooks`), play files via `URL.createObjectURL()`, and match them to your account via `sync_key`.

### 3.2 Web App UI & Windows Desktop Integration
* **Dashboard & Library Views:** **Continue Listening**, **All Books**, **By Series**, and **By Author** with search and completion filters.
* **Cross-Device Resume Banner:** Automatically detects when your Phone or Tablet is ahead (`> 30s`) and offers a one-click **"Resume from [Device] at Chapter X — MM:SS"** prompt.
* **Windows 10/11 Media Keys (`navigator.mediaSession`):** Integrates with Windows hardware Play/Pause/Skip keys and the Windows volume/lock-screen media overlay, displaying cover art and chapter titles.
* **Keyboard Shortcuts:** `Space` (Play/Pause), `Left/Right Arrow` (-15s / +30s), `[` / `]` (Playback Speed).

---

## 4. Phased Implementation Roadmap

### Phase 1: Backend API & Sync Core (`backend-api`) — Days 1–3
* Set up SQL tables (`users`, `user_books`, `book_chapters`, `bookmarks`, `cache_entries`).
* Build JWT Auth endpoints and `GET/POST /api/v1/sync` progress endpoints.

### Phase 2: Backend TDLib Indexer & 850 MB Stream Cache — Days 4–7
* Integrate TDLib on the backend to index your Telegram Group (`sync-catalog`).
* Implement the 850 MB LRU cache worker and `HTTP 206` streaming endpoint (`telegram_streaming_cache_plan.md`).

### Phase 3: Standalone Web App (`web-player`) — Days 8–12
* Build React + TypeScript SPA with Auth, Library views (All, Series, Author), HTML5 Range audio player, `navigator.mediaSession`, and real-time progress sync.

### Phase 4: Connect Flutter Mobile App (`mobile-app`) — Days 13–15
* Connect the Android Phone & Tablet Flutter app to `/api/v1/sync` so progress stays unified across Mobile, Web, and Telegram.
