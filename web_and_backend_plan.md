# Architecture & Feature Plan: Separate Backend REST API & Standalone Web App

## 1. System Architecture Overview
This architecture decouples your ecosystem into **three independent components** so each platform uses the best tool for its environment while sharing a unified user account and playback state:

1. **Backend REST API & Auth Server (`audiobook-sync-api`):**
   * Hosted on your free hosting account.
   * Manages **User Accounts** (registration, login, JWT/Bearer tokens), **Library Catalog Metadata** (covers, series, chapters), and **Multi-Device Playback State** (exact chapter, millisecond position, playback speed, bookmarks).
   * Stores **zero heavy audio files**—only lightweight JSON metadata and timestamps.
2. **Standalone Web App (`audiobook-web-player`):**
   * Hosted as a static website on your free host alongside the API (built with **React / Next.js**, **Vue**, or **Vanilla TypeScript + Tailwind**).
   * Lets you listen on your **Windows 10/11 PC** (or any browser) by loading local audiobook folders directly from your PC's hard drive via the browser's **File System Access API** (`window.showDirectoryPicker()`), without uploading gigabytes of audio to your server.
   * Automatically syncs playback progress with your Backend REST API in real time.
3. **Mobile App (`Audiobook-Player` — Flutter Android/Tablet):**
   * Plays local folders (SAF) and Telegram Group downloads (TDLib), syncing progress to the exact same REST API account.

```text
+-----------------------+       +-----------------------+       +-----------------------+
|   Android Phone /     |       |   Android Tablet      |       |   Windows 10/11 PC    |
|   Flutter App         |       |   Flutter App         |       |   Standalone Web App  |
| (Local + Telegram)    |       | (Local + Telegram)    |       | (Local PC Disk API)   |
+-----------+-----------+       +-----------+-----------+       +-----------+-----------+
            |                               |                               |
            +---------------+---------------+---------------+---------------+
                            |  HTTPS JSON (Auth + Sync State)
                            v
            +-----------------------------------------------+
            |        Backend REST API (Free Host)           |
            |  • User Accounts & Auth (JWT / API Tokens)    |
            |  • Cross-Device Book Registry (sync_key)      |
            |  • Playback State, Speed & Bookmarks          |
            +-----------------------------------------------+
```

---

## 2. Backend REST API Specifications (`audiobook-sync-api`)

Designed to run effortlessly on free/shared hosting environments (e.g., **PHP 8+ with MySQL/SQLite**, **Node.js + Express**, or **Python FastAPI**).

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

#### `user_books` Table (Library & Playback State per User)
```sql
CREATE TABLE user_books (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    sync_key VARCHAR(255) NOT NULL,          -- e.g., "asin:B002V5D16E" or "hash:..."
    title VARCHAR(255) NOT NULL,
    author VARCHAR(255),
    series VARCHAR(255),
    series_index DOUBLE,
    narrator VARCHAR(255),
    cover_url TEXT,                          -- Audnexus / Open Library URL (no file hosting needed)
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

#### `bookmarks` Table
```sql
CREATE TABLE bookmarks (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    sync_key VARCHAR(255) NOT NULL,
    chapter_index INT NOT NULL,
    position_ms BIGINT NOT NULL,
    note TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);
```

---

### 2.2 REST API Endpoints

#### A. Authentication Endpoints
* **`POST /api/v1/auth/register`**
  * Body: `{ "email": "...", "username": "...", "password": "..." }`
  * Returns: `201 Created` + JWT `access_token`.
* **`POST /api/v1/auth/login`**
  * Body: `{ "email": "...", "password": "..." }`
  * Returns: `200 OK` + `{ "access_token": "eyJ...", "user": { "id": 1, "username": "..." } }`.
* **`GET /api/v1/auth/me`** *(Requires `Authorization: Bearer <token>`)*
  * Validates session and returns user profile + active devices list.

#### B. Library & Playback Sync Endpoints *(All require `Authorization: Bearer <token>`)*
* **`GET /api/v1/books`**
  * Returns the user's full synced catalog (all books across devices, sorted by `updated_at DESC`), powering the **"Continue Listening"** shelf on every device even before files are opened.
* **`GET /api/v1/sync?since={iso_timestamp}`**
  * Delta sync endpoint: returns only books whose `updated_at` is newer than `since`.
* **`POST /api/v1/sync`**
  * Upserts one or multiple book progress records (`sync_key`, `current_chapter_index`, `current_position_ms`, `playback_speed`, `is_finished`, `last_device_name`, `updated_at`).
  * **Conflict Resolution:** Server accepts the update if `incoming.updated_at > db.updated_at` (with a 5-second grace window favoring furthest `current_position_ms`).
* **`GET /api/v1/books/{sync_key}/bookmarks` & `POST /api/v1/books/{sync_key}/bookmarks`**
  * Fetch or create timestamped notes synced across Web, Phone, and Tablet.

---

## 3. Standalone Web App Specifications (`audiobook-web-player`)

A dedicated Single Page Application (SPA) built with **React + TypeScript + Vite + Tailwind CSS** (compiles to static HTML/JS/CSS files that deploy onto any free web host in seconds).

### 3.1 How the Web App Reads Audiobooks on Windows 10/11 (Zero Server Upload)
Modern Chromium browsers on Windows 10/11 (**Chrome, Edge, Brave**) support the **File System Access API (`showDirectoryPicker`)**:
1. **Select Local Folder on PC:** User clicks **"Open PC Audiobooks Folder"** and picks `D:\Audiobooks`.
2. **Client-Side Scanning in Browser:**
   * JavaScript recursively scans subfolders (`/Dexter/Dexter_book1/`), detects `.m4b`, `.m4a`, and `.mp3` files, and applies natural sorting (`01.mp3` -> `30.mp3`).
   * Uses `music-metadata-browser` (or `jsmediatags` + MP4 atom parser) in-browser to extract embedded covers, durations, and `.m4b` chapters.
   * Stores the directory handle in **IndexedDB** so the user only grants folder permission once.
3. **Instant Local HTML5 Playback:**
   * Plays audio directly from your PC's SSD/HDD via `URL.createObjectURL(file)` using the Web Audio / HTML5 `<audio>` engine—**zero bandwidth used on your free web host**, instant seeking, and variable speed (`0.75x`–`3.0x`).
4. **Automatic Cloud Matching:**
   * Computes the exact same `sync_key` (`asin:...`, `isbn:...`, or `hash:...`) as the Android app, fetches existing progress from your REST API, and displays a **"Resume from Android Phone (Chapter 5 — 14:02)"** banner.

### 3.2 Web App UI Screens & Features
* **Login / Register Screen:** Connects to your REST API account.
* **Dashboard ("Continue Listening"):** Shows all books synced to your account across devices; if a book isn't matched to a local PC folder yet, shows a *"Locate Folder on PC"* button.
* **Library Views:** Grid/List views grouped by **All Books**, **By Series**, and **By Author**, plus ASIN/ISBN metadata lookup via Audnexus/Open Library.
* **Persistent Bottom Player Bar & Full Player Drawer:**
  * Keyboard shortcuts (`Space` = Play/Pause, `Left/Right Arrow` = -15s / +30s, `M` = Mute).
  * Media Session API integration (`navigator.mediaSession`) so Windows 10/11 hardware media keys and lock-screen overlay show the book cover, chapter title, and playback controls.
  * Auto-syncs progress to `POST /api/v1/sync` every 15 seconds during playback and on `beforeunload` (tab close).

---

## 4. Phased Implementation Roadmap

### Phase 1: Backend REST API (`audiobook-sync-api`) — Days 1–3
* Set up SQL tables (`users`, `user_books`, `bookmarks`).
* Build Auth endpoints (`/register`, `/login`, `/me`) with password hashing (`bcrypt`/`argon2`) and JWT token verification.
* Build Sync endpoints (`GET /books`, `GET /sync`, `POST /sync`, `/bookmarks`) with CORS enabled for your Web App domain.

### Phase 2: Standalone Web App (`audiobook-web-player`) — Days 4–8
* Scaffold React + TypeScript + Tailwind SPA.
* Implement Auth flow + REST API sync client (`Axios` / `Fetch` with offline `localStorage` fallback).
* Implement `showDirectoryPicker()` recursive folder scanner, natural track sorting, and `.m4b` chapter reader.
* Build Web Audio player with `navigator.mediaSession` Windows media key support and real-time progress sync.

### Phase 3: Connect Flutter Android App to Backend API — Days 9–11
* Add Login/Account screen in Flutter Settings.
* Implement `sync_key` matching and background `SyncRepository` in Flutter so Android Phone, Android Tablet, and Windows Web App stay continuously in sync.
