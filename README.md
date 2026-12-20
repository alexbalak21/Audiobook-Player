# 🎧 Audiobook-Player

<p align="center">
  <strong>A modern, offline-first cross-platform audiobook player built with Flutter & <code>just_audio</code></strong><br>
  Smart local folder scanning • M4B chapters & multi-file playlists • Automatic Series & Author grouping • Telegram Group Cloud Library • ASIN/ISBN Metadata & Cover Lookup
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x+-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Desktop-3DDC84?logo=android&logoColor=white" alt="Platform" />
  <img src="https://img.shields.io/badge/Audio-just__audio%20%2B%20audio__service-FF6F00" alt="Audio Engine" />
  <img src="https://img.shields.io/badge/Cloud%20Sync-Telegram%20TDLib-26A5E4?logo=telegram&logoColor=white" alt="Telegram TDLib" />
  <img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License" />
</p>

---

## 📖 Table of Contents

1. [Overview](#-overview)
2. [Key Features](#-key-features)
3. [Architecture & Tech Stack](#️-architecture--tech-stack)
4. [Supported Folder & File Structures](#-supported-folder--file-structures)
5. [Automatic Metadata & Cover Lookup (ASIN / ISBN)](#-automatic-metadata--cover-lookup-asin--isbn)
6. [Telegram Group Cloud Sync (v2.0 Roadmap)](#-telegram-group-cloud-sync-v20-roadmap)
7. [Database Schema](#-database-schema)
8. [Project Directory Structure](#-project-directory-structure)
9. [Getting Started & Installation](#-getting-started--installation)
10. [Development Roadmap](#-development-roadmap)
11. [Edge Cases & Technical Notes](#-edge-cases--technical-notes)
12. [Contributing & License](#-contributing--license)

---

## 🌟 Overview

**Audiobook-Player** is an open-source audiobook player designed for listeners who manage their own DRM-free audiobook collections (`.m4b`, `.m4a`, `.mp3`). 

Unlike generic music players that scramble chapter order or lose playback positions, **Audiobook-Player** mirrors your directory structure, extracts embedded `.m4b` chapters, treats multi-file folders as single unified books, and organizes everything cleanly by **Series** and **Author**.

In addition to local storage scanning via Android's **Storage Access Framework (SAF)**, the project includes an architecture for **Telegram Group Cloud Sync** (using TDLib to stream and download books up to 2 GB/4 GB from a private Telegram group) and **one-click metadata enrichment** using **ASIN** or **ISBN** identifiers.

---

## ✨ Key Features

### 📚 Smart Library & Organization
* **Hybrid File & Folder Detection:** Seamlessly handles both single-file audiobooks (`some_book.m4b`) and multi-file folder audiobooks (`01.mp3`, `02.mp3`, ... `30.mp3`) as unified book entries.
* **Automatic Series & Author Grouping:** Parses nested folder hierarchies (`/audiobooks/Dexter/Dexter_book1`) and embedded tags to populate dedicated **All Books**, **By Series**, and **By Author** views.
* **Natural Alphanumeric Track Sorting:** Ensures `Chapter 2.mp3` always plays before `Chapter 10.mp3`, even when ID3 track tags are missing.
* **Persistent Storage Access (Android SAF):** Pick your root `/audiobooks` folder once using `ACTION_OPEN_DOCUMENT_TREE`—no broad `MANAGE_EXTERNAL_STORAGE` permissions required.
* **Non-Destructive Rescans:** Add, move, or remove books without losing existing playback progress or completion statuses.

### 🎚️ Audiobook-Grade Playback Engine
* **Background Playback & Hardware Controls:** Powered by `just_audio` and `audio_service` with full support for lock-screen notifications, Bluetooth headsets, and Android Auto.
* **M4B Chapter & Multi-File Track Navigation:** Unified chapter drawer works identically whether chapters are embedded inside a single `.m4b` atom or split across 30 `.mp3` files.
* **Variable Playback Speed:** Adjust speed from `0.75x` to `3.0x` (in `0.05x` increments) with pitch correction, remembered per book or globally.
* **Customizable Jump Intervals & Smart Rewind:** Quick `-15s` / `+30s` skip buttons plus optional Smart Rewind (rewinds 3–5 seconds automatically after a long pause).
* **Sleep Timer:** Set timers (`15m`, `30m`, `45m`, `60m`, or **End of Current Chapter**) with smooth audio fade-out.
* **Bulletproof Progress Persistence:** Saves exact chapter index and millisecond timestamp every 5 seconds, on pause, and when the app enters the background.

### 🔍 Automatic Metadata & Cover Enrichment
* **ASIN & ISBN Lookup:** Fetches high-resolution square audiobook covers, narrators, synopses, and **exact series ordering** via **Audnexus**, **Open Library**, and **Google Books** APIs.
* **Bracketed ID Detection:** Simply include `[B002V5D16E]` or `[9780307277886]` in a folder or filename for zero-effort tagging.
* **In-App "Match Book" Tool:** Search by ID, Title, or Author inside the app to fix missing covers or edit metadata manually (with edit locking so rescans never overwrite your changes).

### ☁️ Telegram Group Cloud Sync *(Planned / v2.0)*
* **Personal Cloud Library:** Connect to a private Telegram Group (supporting files up to **2 GB** standard / **4 GB** Premium) via **TDLib**.
* **Topic-Based Series Mapping:** Uses Telegram Forum Topics (`message_thread_id`) to group series/authors automatically.
* **Batch Download Manager:** Browse your entire Telegram audiobook catalog offline and download single `.m4b` files or multi-part `.mp3` books to local cache with one tap.

---

## 🛠️ Architecture & Tech Stack

| Layer | Technology / Package | Responsibility |
| :--- | :--- | :--- |
| **Framework** | [Flutter](https://flutter.dev/) (SDK 3.x+, Dart) | Cross-platform UI, business logic, and state management |
| **Audio Playback** | [`just_audio`](https://pub.dev/packages/just_audio) | Gapless playlist concatenation, `.m4b` seeking, variable speed |
| **Background Audio** | [`audio_service`](https://pub.dev/packages/audio_service) | Android foreground service, media notifications, Bluetooth controls |
| **Local Database** | [`drift`](https://pub.dev/packages/drift) (SQLite) | Relational queries for Series/Author grouping, chapters, and progress |
| **State Management** | [`flutter_riverpod`](https://pub.dev/packages/flutter_riverpod) | Reactive player streams, download queues, and library filters |
| **Android Storage** | Storage Access Framework (`ACTION_OPEN_DOCUMENT_TREE`) | Persistent URI permissions for user-selected audiobook folders |
| **Metadata Parsing** | `audio_metadata_reader` / `ffmpeg_kit_flutter_audio` | Extracting ID3 tags, embedded cover art, and `.m4b` chapter timestamps |
| **Cloud Sync (v2)** | **TDLib** (`libtdjson`) | User-authenticated Telegram Group history & 2 GB/4 GB file downloads |
| **Public APIs** | [Audnexus](https://audnex.us/), [Open Library](https://openlibrary.org/), [Google Books](https://developers.google.com/books) | Free ASIN/ISBN metadata and square cover art resolution |

---

## 📂 Supported Folder & File Structures

The local scanner supports flexible directory layouts out of the box:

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

### Cover Art Resolution Priority
1. **Cached API Cover** (fetched via ASIN/ISBN lookup)
2. **Embedded Audio Artwork** (`.m4b` atom or ID3 `APIC` frame)
3. **Local Folder Image** (`cover.jpg`, `cover.png`, `folder.jpg`)
4. **Generated Typographic Cover** (clean fallback displaying Book Title & Author/Series initials)

---

## 🔍 Automatic Metadata & Cover Lookup (ASIN / ISBN)

No API keys are required. The metadata service detects the ID type automatically:

* **ASIN (`B0...` — 10 chars):** Queries **Audnexus API** (`https://api.audnex.us/books/{asin}?region=us`), returning square audiobook cover art, narrators, synopsis, and `seriesPrimary` name + position. Supports regional lookups (`us`, `uk`, `fr`, `de`, `es`, `it`, `ca`, `au`, `jp`).
* **ISBN-10 / ISBN-13:** Queries **Open Library API** (`https://openlibrary.org/isbn/{isbn}.json`) with automatic fallback to **Google Books API**.

### Metadata Priority Hierarchy
1. **Manual User Edits** inside the app (`is_metadata_locked = true`)
2. **Explicit Telegram `#BOOK` Caption Fields**
3. **Public API Result (`ASIN` / `ISBN`)**
4. **Embedded File Tags & Folder Path Hierarchy**

---

## ☁️ Telegram Group Cloud Sync (v2.0 Roadmap)

To use a private Telegram Group as a cloud library (supporting up to **2 GB** per file on free accounts, **4 GB** on Premium), **Audiobook-Player** uses **TDLib** rather than the Bot API (which is capped at 20 MB downloads).

### Recommended Telegram Upload Convention
1. **Enable Group Topics (Forum Mode):** Create one **Topic** per Series or Author (e.g., Topic: `Dexter`). Every message inside that topic automatically inherits `series = "Dexter"`.
2. **Tag Multi-Part Books with a `#BOOK` Header:** Attach a caption to the first file (or send a text message immediately before uploading the files):
   ```text
   #BOOK
   ID: B002V5D16E
   Parts: 24
   ```
   *(Or provide explicit fields if no ASIN/ISBN is available:)*
   ```text
   #BOOK
   Title: Darkly Dreaming Dexter
   Author: Jeff Lindsay
   Series: Dexter
   Index: 1
   Parts: 24
   ```
3. **Upload Files:** Upload `.m4b` files as Documents or `.mp3`/`.m4a` tracks as Audio with zero-padded filenames (`01.mp3`, `02.mp3` ... `24.mp3`). The parser collects consecutive audio messages until `Parts` is reached or the next `#BOOK` / `#END` marker appears.

---

## 🗄️ Database Schema

Built with **Drift (SQLite)** to support fast relational queries across local and Telegram-synced books:

### `books` Table
| Column | Type | Description |
| :--- | :--- | :--- |
| `id` | `TEXT (PK)` | Unique UUID for the book |
| `title` | `TEXT` | Display title |
| `author` | `TEXT` | Author name (defaults to `"Unknown Author"`) |
| `series` | `TEXT (Nullable)` | Series name for grouping |
| `series_index` | `REAL (Nullable)` | Order within series (e.g., `1.0`, `2.0`, `2.5`) |
| `narrator` | `TEXT (Nullable)` | Narrator name (from tags or Audnexus API) |
| `description` | `TEXT (Nullable)` | Book synopsis |
| `source_type` | `TEXT` | `'local'` or `'telegram'` |
| `root_uri` | `TEXT` | Local SAF URI or cache path |
| `is_multi_file` | `BOOLEAN` | `true` for folder/multi-part books, `false` for single-file |
| `external_id` | `TEXT (Nullable)` | Detected ASIN or ISBN |
| `is_metadata_locked` | `BOOLEAN` | Prevents rescans from overwriting manual user edits |
| `total_duration_ms` | `INTEGER` | Total runtime across all chapters |
| `current_chapter_index` | `INTEGER` | Active chapter index (`0`-based) |
| `current_position_ms` | `INTEGER` | Exact playback position within current chapter |
| `is_finished` | `BOOLEAN` | Completion flag |
| `download_status` | `TEXT` | `'downloaded'`, `'not_downloaded'`, `'queued'`, `'downloading'` |
| `telegram_chat_id` | `INTEGER (Nullable)` | Telegram Group ID (v2.0) |
| `telegram_topic_id` | `INTEGER (Nullable)` | Telegram Forum Topic `message_thread_id` (v2.0) |
| `last_played_at` | `DATETIME (Nullable)` | Timestamp for "Continue Listening" sorting |
| `added_at` | `DATETIME` | Timestamp when indexed |

### `chapters` Table
| Column | Type | Description |
| :--- | :--- | :--- |
| `id` | `INTEGER (PK)` | Auto-increment primary key |
| `book_id` | `TEXT (FK)` | References `books.id` |
| `index` | `INTEGER` | `0`-based chapter order |
| `title` | `TEXT` | Chapter name (from `.m4b` atom or cleaned filename) |
| `file_uri` | `TEXT` | Local file URI |
| `telegram_file_id` | `TEXT (Nullable)` | Persistent TDLib `remote.id` (v2.0) |
| `start_ms` | `INTEGER` | `0` for multi-file tracks; exact offset for `.m4b` chapters |
| `duration_ms` | `INTEGER` | Duration of this chapter/track |

---

## 📁 Project Directory Structure

```text
Audiobook-Player/
├── android/                         # Android manifest, SAF permissions, foreground service config
├── ios/                             # iOS runner & AVAudioSession background configuration
├── lib/
│   ├── core/
│   │   ├── constants/               # Supported extensions, regex patterns, API endpoints
│   │   ├── theme/                   # Material 3 dark/light themes & typography
│   │   └── utils/                   # Natural sorting, duration formatters, ID detectors
│   ├── data/
│   │   ├── database/                # Drift SQLite tables, DAOs, and migrations
│   │   ├── models/                  # Domain models (Book, Chapter, MetadataResult)
│   │   ├── repositories/            # Library, Metadata, Playback, and Telegram repositories
│   │   └── services/
│   │       ├── audio_handler.dart   # audio_service + just_audio background playback engine
│   │       ├── saf_scanner.dart     # Recursive Android SAF folder scanner & M4B parser
│   │       ├── metadata_api.dart    # Audnexus, Open Library, and Google Books clients
│   │       └── telegram_sync.dart   # TDLib client, #BOOK parser & download queue (v2.0)
│   ├── presentation/
│   │   ├── providers/               # Riverpod state notifiers & stream providers
│   │   ├── screens/
│   │   │   ├── home/                # Continue Listening, In Progress & Recently Added
│   │   │   ├── library/             # All Books, By Series, and By Author tabs
│   │   │   ├── book_detail/         # Chapter list, synopsis, Match Book & Edit Metadata
│   │   │   ├── player/              # Full-screen Now Playing view, speed & sleep timer
│   │   │   └── settings/            # Folder picker, region preference, Telegram login
│   │   └── widgets/                 # Mini-player bar, BookCard, CoverArt, ProgressRing
│   └── main.dart                    # App entry point & AudioService initialization
├── test/                            # Unit & widget tests (scanner, natural sort, ID parser)
├── pubspec.yaml
└── README.md
```

---

## 🚀 Getting Started & Installation

### Prerequisites
* **Flutter SDK:** `3.19.0` or higher (`flutter doctor` passing)
* **Android Studio / SDK:** Android API 24+ (Android 7.0 Nougat minimum; API 34 target)
* **Physical Android Device or Emulator** (recommended for testing SAF folder permissions and background audio controls)

### 1. Clone the Repository
```bash
git clone https://github.com/<your-username>/Audiobook-Player.git
cd Audiobook-Player
```

### 2. Install Dependencies & Generate Database Code
```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

### 3. Configure Android Permissions
Ensure `android/app/src/main/AndroidManifest.xml` includes the required media playback foreground service permissions:
```xml
<uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" />
<uses-permission android:name="android.permission.WAKE_LOCK" />
<uses-permission android:name="android.permission.INTERNET" />
```

### 4. Run the App
```bash
flutter run
```

### 5. First-Time Setup in App
1. Open **Settings -> Audiobook Folder** and select your root `/audiobooks` directory.
2. Wait for the initial background scan to index your `.m4b`, `.m4a`, and `.mp3` files.
3. *(Optional)* Select your preferred **Metadata Region** (e.g., `US`, `UK`, `FR`) for ASIN lookups.

---

## 🗺️ Development Roadmap

- [x] **Architecture & Specifications:** Core local player, Telegram TDLib sync, and ASIN/ISBN metadata plans
- [ ] **Phase 1 — Core Audio Engine:** `just_audio` + `audio_service` integration, `.m4b` chapter seeking, variable speed, and lock-screen controls
- [ ] **Phase 2 — Local SAF Scanner & DB:** Drift SQLite schema, `ACTION_OPEN_DOCUMENT_TREE` scanner, natural track sorting, and cover extraction
- [ ] **Phase 3 — Library UI & Grouping:** Home, All Books, By Series, By Author views, Book Detail screen, and Mini-Player
- [ ] **Phase 4 — Metadata & Cover Lookup:** ASIN/ISBN auto-detection, Audnexus & Open Library clients, and in-app "Match Book" modal
- [ ] **Phase 5 — Telegram Group Cloud Sync (v2.0):** TDLib authentication, Forum Topic mapping, `#BOOK` parser, and batch download manager

---

## 💡 Edge Cases & Technical Notes

* **SAF Performance on Large Libraries:** Reading metadata over Android's `DocumentFile` API can bottleneck the UI thread on libraries with 500+ files. All recursive scanning and cover caching run inside background Dart Isolates.
* **Single `.m4b` vs. Multi-File Seeking:** Tapping a chapter in a multi-file book seeks to `(trackIndex, 0ms)` inside a `ConcatenatingAudioSource`, whereas tapping a chapter in a single `.m4b` file seeks directly to `chapter.start_ms` on the single audio source without reloading.
* **TDLib File ID Persistence (v2.0):** Local TDLib integer `file.id` values can change when cache is cleared; the database strictly persists `file.remote.id` (`remote_file_id`) and resolves it via `getRemoteFile` before downloading.

---

## 🤝 Contributing & License

Contributions, bug reports, and feature suggestions are welcome! Feel free to open an issue or submit a pull request.

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.
