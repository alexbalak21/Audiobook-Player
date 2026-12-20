# Feature Plan: Multi-Device Playback Sync & Windows / Web Companion

## 1. Overview & Architecture
This feature enables seamless cross-device playback synchronization across your **Android Phone**, **Android Tablet**, **Windows 10/11 PC**, and **Web Browser**. You can pause an audiobook on your phone, open your tablet or PC at home, and immediately resume from the exact chapter and second—even if your local folder paths differ between devices.

### Why Your Free REST API + Website Host Is Ideal
Because your existing host supports a **REST API + Website**, you do **not** need to stream heavy audio files through your server (which would exhaust free-tier bandwidth and storage). Instead:
* **Audio Files Stay Decentralized:** Your phone/tablet/PC play audio locally from disk or download directly from your **Telegram Group** (via TDLib).
* **Your Server Only Syncs Lightweight JSON State:** Playback progress, bookmarks, playback speed, and book matching keys (`~500 bytes` per sync) are sent to your REST API.
* **Web App & Windows App:** Because you chose **Flutter**, the exact same codebase compiles natively to **Windows Desktop (`flutter build windows`)** and **Web (`flutter build web`)**, which you can host directly on your free website host.

---

## 2. Cross-Device Book Identification (Solving Different File Paths)
On your phone, a book might live at `/storage/emulated/0/audiobooks/Dexter/Book1.m4b`, while on your Windows PC it lives at `D:\Media\Books\Dexter_Book_1.m4b`. To ensure all devices recognize it as the **exact same book**, every book generates a deterministic **`sync_key`** using the following priority order:

1. **External ID (Best):** `asin:B002V5D16E` or `isbn:9780307277886` (if matched via Audnexus/Open Library).
2. **Telegram Reference:** `tg:{chat_id}:{header_msg_id}` (if synced from your Telegram Group).
3. **Normalized Title + Total Duration Hash:** `hash:{sha256(lowercase(clean_title) + "_" + rounded_duration_seconds)}` (works automatically even for untagged local files across Windows and Android).

---

## 3. REST API Specifications (Lightweight Backend)

You can implement this REST API on your free host using **PHP + SQLite/MySQL**, **Node.js (Express)**, or **Python (FastAPI/Flask)**—whichever your host supports best.

### 3.1 Authentication
* Simple **Bearer API Token** configured once in the app's **Settings -> Cloud Sync** screen (`Authorization: Bearer <USER_SECRET_TOKEN>`), keeping your personal sync endpoint private without complex OAuth flows.

### 3.2 Endpoints

#### `GET /api/v1/sync?since={iso_timestamp}`
Fetches all progress updates modified across other devices since the client's last sync timestamp.
* **Response (`200 OK`):**
```json
{
  "server_time": "2026-12-20T10:56:00Z",
  "records": [
    {
      "sync_key": "asin:B002V5D16E",
      "title": "Darkly Dreaming Dexter",
      "author": "Jeff Lindsay",
      "series": "Dexter",
      "series_index": 1.0,
      "current_chapter_index": 4,
      "current_position_ms": 842500,
      "total_duration_ms": 28400000,
      "playback_speed": 1.25,
      "is_finished": false,
      "device_name": "Pixel 8 Pro",
      "updated_at": "2026-12-20T10:54:12Z"
    }
  ]
}
```

#### `POST /api/v1/sync`
Pushes local playback progress updates from the active device to the server.
* **Conflict Resolution Rule (Last-Write-Wins + Furthest-Progress Guard):**
  * The server compares `updated_at` timestamps. If the incoming timestamp is newer, it updates the record.
  * If timestamps are within 10 seconds of each other, it keeps the record with the further playback position so stale background pings never overwrite active listening.

#### `GET /api/v1/bookmarks/{sync_key}` & `POST /api/v1/bookmarks` *(Optional)*
Syncs timestamped audio notes/bookmarks across devices.

---

## 4. Client Sync Behavior (Android, Windows & Web)

### 4.1 When Sync Triggers
* **On App Launch / Resume:** Calls `GET /api/v1/sync?since={last_sync_at}` immediately upon opening the app.
* **During Playback:** Pushes `POST /api/v1/sync` every **30 seconds** while playing, and immediately on **Pause**, **Chapter Change**, or **App Close**.
* **Offline Queue:** If you listen on a plane or without internet, progress saves locally in SQLite with `needs_sync = true` and automatically pushes the moment internet connectivity returns.

### 4.2 Smart Resume Prompt UX
When you open your **Tablet** or **Windows PC** and a newer position exists from your **Phone**:
* If the difference is small (`< 30 seconds`), silently update the progress bar.
* If another device is ahead by `> 30 seconds`, display a non-intrusive banner/dialog on the book:
  > *"Resume from **Pixel 8 Pro** at **Chapter 5 — 14:02**? (2 mins ago)"* -> **[Resume]** / **[Stay Here]**

---

## 5. Windows 10/11 & Web App Strategy (Single Flutter Codebase)

Because Flutter supports multi-platform compilation out of the box, you can deliver both desktop and web companions with minimal extra code:

### Option A: Windows 10/11 Desktop App (`flutter build windows`) — *Recommended*
* **Full Offline + Telegram Support:** Runs natively on Windows 10/11, supports local `C:\Audiobooks` folder scanning (`file_picker` + `dart:io`), native `just_audio` playback (`just_audio_windows` / `media_kit`), and full **TDLib** Telegram Group downloads.
* **System Tray & Media Keys:** Supports Windows keyboard Play/Pause/Next media keys and Windows 10/11 lock-screen/volume flyout controls.

### Option B: Web App (`flutter build web`) — *Hosted on Your Free Website*
* Deploy the compiled static web bundle (`build/web`) directly onto your free web host alongside your REST API.
* **How Audio Works on Web:**
  * Stream audio directly from Telegram (via TDLib WebAssembly / HTTP range bridge) or pick local audio files from your PC via browser file picker (`FilePicker`).
  * Uses HTML5 Audio under the hood (`just_audio` natively supports Flutter Web!) and syncs progress with your REST API.

---

## 6. Database Schema Extensions (Extending `plan.md`)

### Server-Side Table (`sync_progress` — MySQL / SQLite on Host)
```sql
CREATE TABLE sync_progress (
    sync_key VARCHAR(255) PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    author VARCHAR(255),
    series VARCHAR(255),
    series_index DOUBLE,
    current_chapter_index INT NOT NULL DEFAULT 0,
    current_position_ms BIGINT NOT NULL DEFAULT 0,
    total_duration_ms BIGINT NOT NULL DEFAULT 0,
    playback_speed DOUBLE NOT NULL DEFAULT 1.0,
    is_finished BOOLEAN NOT NULL DEFAULT FALSE,
    device_name VARCHAR(100),
    updated_at DATETIME NOT NULL
);
```

### Client-Side Additions to Local SQLite (`books` Table)
* `sync_key` (String, Indexed — deterministic cross-device identifier)
* `last_synced_at` (DateTime, Nullable)
* `needs_sync` (Boolean, Default `false` — offline retry flag)
* `last_sync_device` (String, Nullable — e.g., `"Pixel 8 Pro"`, `"Windows PC"`)

---

## 7. Implementation Roadmap (v3.0 — Multi-Device & Desktop/Web)

1. **Backend Setup (Day 1):** Deploy the lightweight `GET/POST /api/v1/sync` REST API + database table on your free hosting account with Bearer token authentication.
2. **Sync Engine in Flutter (Days 2–3):** Implement `sync_key` generator, `SyncRepository` (with offline queue via `connectivity_plus`), and the "Resume from [Device]" banner in the Book Detail & Home screens.
3. **Windows Desktop Build (Days 4–5):** Add `dart:io` local folder scanner alongside Android SAF (using conditional platform abstraction `LibraryScanner`) and compile `flutter build windows`.
4. **Web Companion Deployment (Days 6–7):** Build `flutter build web` and upload the static frontend to your free web host URL.
