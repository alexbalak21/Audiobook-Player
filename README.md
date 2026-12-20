# 🎧 Audiobook-Player

<p align="center">
  <strong>A cross-platform audiobook ecosystem: Flutter Mobile App + Standalone Web Player + REST API & Telegram Streaming Server</strong><br>
  Smart local folder scanning • M4B chapters & multi-file playlists • Series & Author grouping • Telegram Group Cloud Library • Server-side 1 GB Sliding-Window Streaming • Multi-Device Playback Sync • ASIN/ISBN Metadata Lookup
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Mobile-Flutter%203.x%2B-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Web%20App-React%20%2B%20TypeScript-61DAFB?logo=react&logoColor=black" alt="Web App" />
  <img src="https://img.shields.io/badge/Audio-just__audio%20%2B%20HTML5%20Range-FF6F00" alt="Audio Engine" />
  <img src="https://img.shields.io/badge/Cloud%20Sync-Telegram%20TDLib-26A5E4?logo=telegram&logoColor=white" alt="Telegram TDLib" />
  <img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License" />
</p>

---

## 📖 Table of Contents

1. [Ecosystem Architecture](#-ecosystem-architecture)
2. [Key Features](#-key-features)
3. [Tech Stack](#-tech-stack)
4. [Supported Folder & File Structures](#-supported-folder--file-structures)
5. [Automatic Metadata & Cover Lookup (ASIN / ISBN)](#-automatic-metadata--cover-lookup-asin--isbn)
6. [Telegram Group Cloud & 1 GB Server Streaming](#-telegram-group-cloud--1-gb-server-streaming)
7. [Multi-Device Playback Sync](#-multi-device-playback-sync)
8. [Database Schema](#-database-schema)
9. [Repository & Project Structure](#-repository--project-structure)
10. [Getting Started](#-getting-started)
11. [Development Roadmap](#-development-roadmap)
12. [License](#-license)

---

## 🏗️ Ecosystem Architecture

**Audiobook-Player** is designed as a **three-component ecosystem** so you can listen seamlessly across your **Android Phone**, **Android Tablet**, and **Windows 10/11 PC**:

```text
+-----------------------+       +-----------------------+       +-----------------------+
|   Android Phone       |       |   Android Tablet      |       |   Windows 10/11 PC    |
|   (Flutter App)       |       |   (Flutter App)       |       | (Standalone Web App)  |
| Local SAF + TG Cache  |       | Local SAF + TG Cache  |       | Local Disk / Stream   |
+-----------+-----------+       +-----------+-----------+       +-----------+-----------+
            |                               |                               |
            +---------------+---------------+---------------+---------------+
                            |  HTTPS JSON Sync + HTTP 206 Audio Stream
                            v
            +-----------------------------------------------+
            |        Backend REST API & Stream Server       |
            |  • User Accounts & JWT Auth                   |
            |  • Cross-Device Playback State (sync_key)     |
            |  • TDLib Telegram Client + 850 MB LRU Cache   |
            +-----------------------+-----------------------+
                                    | TDLib Byte-Range Download
                                    v
            +-----------------------------------------------+
            |        Private Telegram Audiobook Group       |
            |      (Stores 2 GB / 4 GB Audio Files)         |
            +-----------------------------------------------+
```

1. **Mobile App (`mobile-app/` — Flutter):** Offline-first Android app using `just_audio` + `audio_service`, local folder scanning (SAF), and direct Telegram Group downloads via TDLib.
2. **Backend REST API & Streamer (`backend-api/`):** Lightweight server managing User Accounts, cross-device playback progress, Telegram Group catalog indexing, and an **850 MB sliding-window LRU cache** that streams audio to browsers via `HTTP 206 Partial Content`.
3. **Standalone Web App (`web-player/` — React + TypeScript):** Runs in any browser on Windows 10/11; streams audiobooks directly from your Backend Server (backed by Telegram) or plays local PC folders via the File System Access API (`showDirectoryPicker`), keeping playback synced across all devices.

---

## ✨ Key Features

### 📚 Smart Library & Organization
* **Hybrid File & Folder Detection:** Seamlessly handles standalone files (`some_book.m4b`) and multi-file folder audiobooks (`01.mp3` ... `30.mp3`) as unified book entries.
* **Automatic Series & Author Grouping:** Parses nested directory hierarchies (`/audiobooks/Dexter/Dexter_book1`) and metadata tags into **All Books**, **By Series**, and **By Author** views.
* **Natural Alphanumeric Track Sorting:** Guarantees `Chapter 2.mp3` always plays before `Chapter 10.mp3`.
* **Persistent Android Storage Access (SAF):** Select your root `/audiobooks` folder once via `ACTION_OPEN_DOCUMENT_TREE` without broad storage permissions.

### 🎚️ Audiobook-Grade Playback
* **Background Playback & Hardware Controls:** Lock-screen notifications, Bluetooth headsets, Android Auto (`audio_service`), and Windows hardware media keys (`navigator.mediaSession`).
* **Unified Chapter Drawer:** Works identically for embedded `.m4b` chapters and multi-file `.mp3`/`.m4a` tracks.
* **Variable Speed & Sleep Timer:** `0.75x`–`3.0x` playback speed (`0.05x` increments), `-15s / +30s` skip intervals, Smart Rewind, and sleep timer with fade-out.

### ☁️ Telegram Cloud Library & 1 GB Smart Streaming
* **2 GB / 4 GB File Support:** Uses **TDLib** (user client) instead of the 20 MB-limited Bot API.
* **Forum Topic Mapping:** Automatically maps Telegram Group Topics (`message_thread_id`) to Series or Authors.
* **1 GB Server Storage Optimization:** Backend streams active chapters or **20 MB byte slices** of large `.m4b` files via `HTTP 206` range requests while enforcing an **850 MB LRU eviction cap**.

### 🔄 Multi-Device Playback Sync & Metadata Enrichment
* **Instant Cross-Device Resume:** Pause on your phone, open your tablet or Windows Web App, and resume from the exact chapter and millisecond.
* **Zero-Config ASIN / ISBN Lookup:** Automatically fetches high-res square covers, narrators, synopses, and series ordering from **Audnexus**, **Open Library**, and **Google Books**.

---

## 🛠️ Tech Stack

| Component | Technologies |
| :--- | :--- |
| **Mobile App** | Flutter 3.x+ (Dart), `just_audio`, `audio_service`, `drift` (SQLite), `flutter_riverpod`, Android SAF, TDLib |
| **Web Player** | React, TypeScript, Vite, Tailwind CSS, HTML5 `<audio>` Range Streaming, File System Access API, `navigator.mediaSession` |
| **Backend API & Streamer** | Node.js (Express/Fastify) or Python (FastAPI) or PHP 8+, MySQL / SQLite, JWT Auth, TDLib (`libtdjson`) |
| **Metadata APIs** | [Audnexus](https://audnex.us/) (ASIN), [Open Library](https://openlibrary.org/) (ISBN), [Google Books](https://developers.google.com/books) |

---

## 📂 Supported Folder & File Structures

```text
/audiobooks/                                  <-- Selected Root Folder
├── Standalone_Book.m4b                       <-- Single-file book (with embedded chapters)
├── Another_Book [B08G9PRS1K].m4b             <-- Auto-fetches metadata via ASIN
├── Dexter/                                   <-- Grouped as Series: "Dexter"
│   ├── Dexter_book1/                         <-- Multi-file book (sorted naturally)
│   │   ├── 01 - Chapter 1.mp3
│   │   ├── 02 - Chapter 2.mp3
│   │   └── cover.jpg
│   └── Dexter_book2.m4b                      <-- Single-file book inside same Series
└── Stephen King/                             <-- Depth 3: Author -> Series -> Book
    └── The Dark Tower/
        └── 01 - The Gunslinger [B019N92622]/
            ├── Part 01.m4a
            └── Part 02.m4a
```

---

## 🔍 Automatic Metadata & Cover Lookup (ASIN / ISBN)

* **ASIN (`B0...`):** Queries **Audnexus API** (`https://api.audnex.us/books/{asin}?region=us`), retrieving square audiobook cover art, narrators, synopsis, and `seriesPrimary` name + index. Supports regional lookups (`us`, `uk`, `fr`, `de`, `es`, `it`, `ca`, `au`, `jp`).
* **ISBN-10 / ISBN-13:** Queries **Open Library API** with fallback to **Google Books API**.
* **Edit Locking:** Manual metadata edits inside the app set `is_metadata_locked = true` so future rescans never overwrite your changes.

---

## ☁️ Telegram Group Cloud & 1 GB Server Streaming

### Uploading Audiobooks to Your Telegram Group
1. **Enable Group Topics (Forum Mode):** Create one **Topic** per Series or Author (e.g., `Dexter`).
2. **Attach a `#BOOK` Header Caption** to the first file (or send it right before uploading a multi-part batch):
   ```text
   #BOOK
   ID: B002V5D16E
   Parts: 24
   ```
   *(Or specify fields manually if no ASIN/ISBN exists: `Title:`, `Author:`, `Series:`, `Index:`, `Parts:`.)*
3. **Upload Files:** Upload `.m4b` files as Documents or `.mp3`/`.m4a` tracks as Audio with zero-padded filenames (`01.mp3` ... `24.mp3`).

### How Server Streaming Works Within 1 GB Storage
* **Multi-File Books:** Backend keeps only `[Chapter N-1, Chapter N, Chapter N+1]` (`~90 MB`) on disk and prefetches the next track automatically.
* **Large `.m4b` Files:** Backend uses TDLib `downloadFile(file_id, priority, offset, limit)` to fetch **20 MB byte slices** around your current timestamp (`~60 MB` total).
* **850 MB LRU Eviction:** Before every new chunk download, the server purges the oldest unplayed files from both disk and TDLib's internal storage.

---

## 🔄 Multi-Device Playback Sync

Every book computes a deterministic **`sync_key`** so all devices recognize it regardless of local folder paths:
1. `asin:{ASIN}` or `isbn:{ISBN}` (if matched)
2. `tg:{chat_id}:{header_msg_id}` (if indexed from Telegram)
3. `hash:{sha256(normalized_title + "_" + duration_sec)}` (fallback for untagged local files)

Clients push progress (`POST /api/v1/sync`) every 15–30 seconds during playback and on pause, and pull updates (`GET /api/v1/sync?since=...`) on launch.

---

## 🗄️ Database Schema

### Server-Side SQL Tables (`backend-api`)
* **`users`:** `id`, `email`, `username`, `password_hash`, `created_at`
* **`user_books`:** `id`, `user_id`, `sync_key`, `title`, `author`, `series`, `series_index`, `narrator`, `cover_url`, `total_chapters`, `total_duration_ms`, `current_chapter_index`, `current_position_ms`, `playback_speed`, `is_finished`, `last_device_name`, `updated_at`
* **`book_chapters`:** `id`, `book_id`, `index`, `title`, `telegram_file_id`, `file_size_bytes`, `start_ms`, `duration_ms`
* **`bookmarks`:** `id`, `user_id`, `sync_key`, `chapter_index`, `position_ms`, `note`, `created_at`
* **`cache_entries`:** `id`, `telegram_file_id`, `chunk_offset`, `chunk_length`, `local_path`, `is_pinned`, `last_accessed_at`

*(Local mobile SQLite schema mirrors `user_books` and `book_chapters` via Drift for full offline playback.)*

---

## 📁 Repository & Project Structure

```text
Audiobook-Player/
├── mobile-app/                      # Flutter Android/Tablet Application
│   ├── lib/
│   │   ├── core/                    # Constants, themes, natural sorting, ID detectors
│   │   ├── data/                    # Drift SQLite DB, repositories, SAF scanner, audio_service, TDLib
│   │   └── presentation/            # Riverpod providers & screens (Home, Library, Player, Settings)
│   └── pubspec.yaml
├── backend-api/                     # REST API, Auth, Sync & 850 MB Telegram Streaming Server
│   ├── src/
│   │   ├── routes/                  # /auth, /books, /sync, /bookmarks, /stream/:chapterId
│   │   ├── services/                # TDLib client, #BOOK parser, LRU cache manager, HTTP 206 streamer
│   │   └── db/                      # SQL migrations & models
│   └── README.md
├── web-player/                      # Standalone React + TypeScript Web App
│   ├── src/
│   │   ├── api/                     # Backend REST API & sync client
│   │   ├── player/                  # HTML5 <audio> Range streamer & File System Access API scanner
│   │   └── components/              # Dashboard, Series/Author views, Mini-Player & Full Player
│   └── package.json
├── docs/                            # Detailed architecture & feature specification documents
└── README.md
```

---

## 🚀 Getting Started

### 1. Backend API & Streaming Server (`backend-api/`)
1. Obtain `api_id` and `api_hash` from [my.telegram.org](https://my.telegram.org).
2. Configure environment variables (`DATABASE_URL`, `JWT_SECRET`, `TG_API_ID`, `TG_API_HASH`, `TG_GROUP_ID`, `CACHE_MAX_MB=850`).
3. Run SQL migrations and start the server.
4. Authenticate your Telegram account once via `/api/v1/telegram/auth` and trigger `/api/v1/telegram/sync-catalog`.

### 2. Standalone Web App (`web-player/`)
```bash
cd web-player
npm install
npm run build   # Outputs static files to dist/ ready for your web host
```
* Log in with your Backend API account to immediately browse and stream your Telegram audiobook catalog, or click **"Open PC Folder"** to play local files from your Windows hard drive.

### 3. Flutter Mobile App (`mobile-app/`)
```bash
cd mobile-app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```
* Select your local `/audiobooks` folder in Settings and sign into your Backend API account to enable multi-device playback sync.

---

## 🗺️ Development Roadmap

- [x] **Architecture & Specifications:** Complete system design across Mobile, Web, Backend API, Telegram TDLib, and ASIN/ISBN lookup
- [ ] **Phase 1 — Flutter Mobile Core:** `just_audio` + `audio_service`, Android SAF scanner, `.m4b` chapters, and Drift SQLite
- [ ] **Phase 2 — ASIN / ISBN Metadata Engine:** Audnexus & Open Library integration + in-app "Match Book" UI
- [ ] **Phase 3 — Backend REST API & Sync:** User auth, `sync_key` matching, and cross-device progress endpoints
- [ ] **Phase 4 — Telegram TDLib & 850 MB Stream Cache:** Backend catalog indexer, LRU eviction worker, and `HTTP 206` streaming endpoint
- [ ] **Phase 5 — Standalone Web Player:** React SPA with backend streaming, local PC folder fallback, and Windows media key support

---

## 📄 License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.
