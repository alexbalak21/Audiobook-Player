# Deployment & Infrastructure Plan: alwaysdata + Render (100% Free Architecture)

## 1. Overview & Why This Split Works
By combining **alwaysdata (Free Plan)** and **Render (Free Web Service)**, you achieve a **100% free, zero-credit-card** production architecture with no expiring databases, no billing surprises, and full Docker support for Telegram streaming (`TDLib`).

| Platform | Role in Ecosystem | Key Specs & Advantages |
| :--- | :--- | :--- |
| **alwaysdata** *(1 Free Account)* | • **Static Web App** (`web-player`)<br>• **Core Auth & Sync REST API**<br>• **Permanent SQL Database** (MariaDB/PostgreSQL)<br>• **Encrypted TDLib Session Backup** | • **1 GB Permanent SSD** (uses `< 40 MB`)<br>• **Always On** (zero cold-start delay for UI & progress sync)<br>• **Permanent Database** (never expires, automatic backups)<br>• **Zero credit card required** |
| **Render** *(1 Free Web Service)* | • **Telegram TDLib Streamer** (Docker)<br>• **Catalog Indexer** (`sync-catalog`)<br>• **Sliding-Window `/tmp` Audio Cache** (`400 MB` cap)<br>• **`HTTP 206` Byte-Range Audio Endpoint** | • **512 MB RAM** (plenty for C++ `libtdjson` + Node/Python)<br>• **Full Docker Support** (bundles `libtdjson` easily)<br>• **750 Free Hours/Month** (covers 1 service 24/7)<br>• **Zero credit card required** |

> **Account Policy Note:** Use **one** free account on alwaysdata (which already supports unlimited sites and databases under your 1 GB quota) and **one** free web service on Render so you stay cleanly within both platforms' Terms of Service and free-hour limits.

---

## 2. System Architecture Diagram

```text
+-------------------------------------------------------------------+
|                   Client Devices (Web & Mobile)                   |
|   • Windows 10/11 PC Browser (React Web Player)                   |
|   • Android Phone & Tablet (Flutter Mobile App)                   |
+-----------------+-------------------------------+-----------------+
                  |                               |
   1. Fast UI, Login, Library &    2. Audio Byte-Range Stream
      Progress Sync (Always On)       (HTTP 206 Partial Content)
                  |                               |
                  v                               v
+---------------------------------+   +---------------------------------+
|      alwaysdata (Free Plan)     |   |    Render (Free Docker Web)     |
|                                 |   |                                 |
|  • https://books.yourdomain.fr  |   | • https://tg-stream.onrender.com|
|    - Static React Web App       |   |   - TDLib (libtdjson) Client    |
|    - Core Auth & Sync API       |   |   - /tmp/tg_cache (400 MB LRU)  |
|  • Permanent MariaDB / Postgres |<->|   - HTTP 206 Range Streamer     |
|    - users, user_books, chapters|   |                                 |
|    - Encrypted TDLib Session    |   +----------------+----------------+
+---------------------------------+                    |
                                           3. TDLib Byte-Range Download
                                              (Active Chapter / 20 MB Slice)
                                                       |
                                                       v
                                      +---------------------------------+
                                      |   Private Telegram Group        |
                                      |  (Stores 2 GB / 4 GB Audiobooks)|
                                      +---------------------------------+
```

---

## 3. Solving Render's Ephemeral Disk & Cold Start

Render's free tier has two behaviors that must be handled cleanly: **ephemeral local disk** (wipes on restart/sleep) and **15-minute idle spin-down** (~30-second wake-up).

### 3.1 Preserving Your Telegram Login Session Across Restarts
Because Render wipes local files when it restarts, storing TDLib's session folder only on Render's disk would force you to re-enter your Telegram login code after every sleep.
* **Solution — Database Session Snapshot:**
  1. When you authenticate Telegram on Render (`POST /api/v1/telegram/auth`), Render zips the tiny TDLib session folder (`~3–5 MB`, excluding downloaded media), encrypts it with your `SESSION_ENCRYPTION_KEY`, and uploads it to a `tdlib_sessions` table on **alwaysdata**.
  2. Whenever Render boots up from sleep, its startup script automatically fetches and extracts that session snapshot from **alwaysdata** before starting TDLib—so your Telegram account stays logged in automatically.

### 3.2 Handling `/tmp` Audio Cache (400 MB LRU Cap)
* Temporary audio files are ideal for ephemeral storage: Render downloads the active `.mp3` chapter or **20 MB `.m4b` byte slice** into `/tmp/tg_cache`.
* An LRU cleanup worker keeps `/tmp/tg_cache` strictly under **400 MB** (leaving plenty of headroom inside Render's 512 MB RAM / container disk).
* When you finish listening and close the app, Render sleeps after 15 minutes and resets `/tmp` automatically.

### 3.3 Eliminating Perceived Cold-Start Delay
* Because your **Web App** and **Sync API** live on **alwaysdata**, your library loads **instantly (`< 200ms`)** when you open the website.
* The moment you load the Web App dashboard, the browser sends a silent background `GET https://tg-stream.onrender.com/health` ping. By the time you browse your books and click **Play**, Render is already awake and ready to stream immediately.

---

## 4. Database Schema Additions (`alwaysdata` SQL)

In addition to `users`, `user_books`, `book_chapters`, and `bookmarks`, add one small table on **alwaysdata** to persist Render's TDLib session:

```sql
CREATE TABLE tdlib_sessions (
    id INT PRIMARY KEY DEFAULT 1,
    encrypted_archive LONGBLOB NOT NULL,
    updated_at DATETIME NOT NULL
);
```

---

## 5. Security Between alwaysdata and Render

1. **Shared Internal API Secret (`INTERNAL_SERVICE_KEY`):**
   * Render and alwaysdata communicate over HTTPS using a shared secret header (`X-Service-Key`) when Render loads/saves the TDLib session or upserts newly indexed Telegram books into alwaysdata's database.
2. **Signed Stream Tokens (`JWT_SECRET`):**
   * Both alwaysdata and Render share the same `JWT_SECRET`.
   * When you press **Play** in the Web App, the frontend passes your signed stream token directly to Render (`GET https://tg-stream.onrender.com/api/v1/stream/{chapter_id}?token=...`), allowing Render to verify your user identity statelessly without an extra round-trip to alwaysdata.

---

## 6. Step-by-Step Deployment Checklist

### Part A: alwaysdata Setup
1. Create a **MariaDB** or **PostgreSQL** database in the alwaysdata admin panel and run the SQL schema (`users`, `user_books`, `book_chapters`, `bookmarks`, `tdlib_sessions`).
2. Create **Site 1** (`app.yourdomain.alwaysdata.net`) pointing to your compiled React static files (`web-player/dist/`).
3. Create **Site 2** (`api.yourdomain.alwaysdata.net`) running your lightweight **Auth & Sync REST API** (PHP 8+, Node.js, or Python WSGI/ASGI).

### Part B: Render Setup
1. Push your `backend-streamer/` folder (containing a `Dockerfile` that installs `libtdjson` + Node.js/Python) to a private GitHub repository.
2. In **Render**, create **1 Free Web Service** connected to that repository.
3. Configure Environment Variables in Render:
   * `ALWAYSDATA_API_URL=https://api.yourdomain.alwaysdata.net`
   * `INTERNAL_SERVICE_KEY=<your-random-secret>`
   * `JWT_SECRET=<same-secret-as-alwaysdata>`
   * `SESSION_ENCRYPTION_KEY=<32-byte-hex-key>`
   * `TG_API_ID=<from-my.telegram.org>`
   * `TG_API_HASH=<from-my.telegram.org>`
   * `TG_GROUP_ID=<your-audiobook-group-id>`
   * `CACHE_MAX_MB=400`
4. Deploy the service, call `/api/v1/telegram/auth` once to log in, and trigger `/api/v1/telegram/sync-catalog` to populate your library.
