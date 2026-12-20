# Audiobook Player App — Project Plan & Technical Specifications

## 1. Project Overview
A cross-platform (Android-first) offline audiobook player built with **Flutter** and **`just_audio`**. The app scans a user-selected root directory on local storage, automatically organizes single-file (`.m4b`, `.mp3`, `.m4a`) and multi-file folder-based audiobooks, extracts metadata/chapters, and groups titles cleanly by **Series**, **Author**, or **All Books**.

---

## 2. Core Functional Specifications

### 2.1 Folder Selection & Storage Access
* **Root Folder Selection:** Users pick a single root directory (e.g., `/storage/emulated/0/audiobooks`) via a Settings screen or first-launch onboarding screen.
* **Persistent Permissions (Android):**
  * Use Storage Access Framework (`ACTION_OPEN_DOCUMENT_TREE`) so the app retains read access across reboots without requesting broad `MANAGE_EXTERNAL_STORAGE` permissions (keeping the app Google Play compliant).
  * Store the persistent tree URI in local preferences (`shared_preferences`).
* **Manual & Incremental Re-scan:**
  * Provide a "Scan Library" trigger with progress feedback (files scanned, books added/updated).
  * Detect added, moved, or deleted files without wiping existing playback progress for unchanged books.

### 2.2 Supported File Formats & Book Detection Rules
The scanner must recursively traverse the selected root folder and classify audiobooks using the following hierarchy rules:

1. **Single-File Audiobook (`.m4b`, `.mp3`, `.m4a`):**
   * Any standalone audio file located directly inside the root folder or inside a Series/Author folder (where the folder contains multiple distinct books rather than tracks of one book) is treated as a **single Book entity**.
   * For `.m4b` files, extract embedded chapter markers (start time, end time, chapter title) and embedded cover art.
2. **Multi-File Folder Audiobook (Folder of `.mp3` / `.m4a` files):**
   * A leaf directory containing multiple `.mp3` or `.m4a` files (e.g., `/audiobooks/Dexter/Dexter_book1/01.mp3`, `02.mp3`...) is treated as **one Book entity**.
   * Individual files inside that folder become the **Chapters/Tracks** of that book, ordered naturally (e.g., `Track 2` comes before `Track 10`, not alphabetical string order).
3. **Cover Art Resolution:**
   * Priority 1: Embedded artwork inside the audio file (`.m4b` / ID3 tag).
   * Priority 2: Image file inside the book folder (`cover.jpg`, `cover.png`, `folder.jpg`).
   * Priority 3: Generated placeholder cover displaying the Book Title and Author/Series initials.

### 2.3 Folder Structure Parsing & Grouping Logic
The app must support nested directory structures such as:
* `/audiobooks/some_book.m4b`
* `/audiobooks/Dexter/Dexter_book1/chapter01.mp3`
* `/audiobooks/Dexter/Dexter_book2.m4b`
* `/audiobooks/Author Name/Series Name/Book 1/`

#### Parsing Strategy (Hybrid Folder + Metadata):
* **Path Depth Inspection:**
  * **Depth 1 (`/root/Book`):** `series = null`, `title = clean(filename/foldername)`.
  * **Depth 2 (`/root/Parent/Book`):** `Parent` is mapped to `series` (and checked against embedded `album` / `artist` tags to distinguish whether `Parent` is an Author or a Series).
  * **Depth 3 (`/root/Author/Series/Book`):** `Author` maps to `author`, `Series` maps to `series`, `Book` maps to `title`.
* **Metadata Enrichment & Overrides:**
  * Read embedded tags (`artist`, `albumArtist`, `album`, `title`, `genre`) to populate missing Author or Series fields.
  * Allow the user to manually edit a book's **Title**, **Author**, **Series**, and **Series Index** (e.g., Book #1, Book #2) inside the app UI so misnamed folders can be fixed easily.

### 2.4 Library Views & Navigation
The main screen features a bottom navigation bar or top tab switcher with four primary views:

1. **Continue Listening (Home):**
   * Hero card for the active audiobook with quick Resume button, remaining time, and progress bar.
   * Horizontal carousel of "In Progress" books and "Recently Added" books.
2. **All Books:**
   * Grid or List view toggle.
   * Sort by: Title (A–Z), Recently Added, Last Played, Duration.
   * Filter by: Unplayed, In Progress, Finished.
3. **By Series:**
   * Collapsible sections or Series cards showing total book count, total duration, and overall completion percentage.
   * Tapping a Series opens the ordered list of books in that series (sorted by Series Index / natural filename order).
4. **By Author:**
   * Grouped list of Authors showing book count.
   * Tapping an Author displays their standalone books and Series sub-groups.

### 2.5 Audio Playback Engine (`just_audio` + `audio_service`)
* **Background Playback & Media Controls:**
  * Full integration with Android lock-screen controls, notification media player, Bluetooth headsets, and Android Auto.
  * Audio focus handling (automatically pause during phone calls or navigation prompts, resume afterward).
* **Audiobook-Specific Controls:**
  * Variable playback speed (`0.75x` to `3.0x` in `0.05x` increments) remembered per book or globally.
  * Configurable skip backward / forward buttons (default: `-15s` / `+30s`).
  * Chapter selector drawer/sheet showing chapter titles, durations, and current active chapter (works seamlessly for both `.m4b` internal chapters and multi-file `.mp3`/`.m4a` tracks).
  * Sleep timer (15m, 30m, 45m, 60m, End of Current Chapter) with gentle volume fade-out.
* **Reliable Position Persistence:**
  * Save exact playback position (`chapterIndex` + `positionMs`) to local database every 5 seconds during playback, immediately on pause, and on app lifecycle backgrounding.
  * Optional "Smart Rewind" (automatically rewind 3–5 seconds when resuming after a long pause).

---

## 3. Recommended Tech Stack & Flutter Packages

| Layer | Package / Tool | Purpose |
| :--- | :--- | :--- |
| **Framework** | Flutter (SDK 3.x+, Dart) | Cross-platform UI and business logic |
| **Audio Engine** | `just_audio` | Core playback, gapless playlist concatenation, speed/pitch control |
| **Background Service** | `audio_service` | Lock-screen notifications, Bluetooth events, background isolate |
| **Local Database** | `drift` (SQLite) or `isar` | Fast relational queries for Series/Author grouping and progress tracking |
| **State Management** | `riverpod` (`flutter_riverpod`) | Reactive UI updates for player state, progress bars, and library filters |
| **Folder Picker (SAF)** | `saf` or custom MethodChannel (`ACTION_OPEN_DOCUMENT_TREE`) | Persistent read access to user-chosen Android folders |
| **Metadata & Chapters** | `audio_metadata_reader` / `ffmpeg_kit_flutter_audio` | Extracting ID3 tags, cover art, and `.m4b` chapter timestamps |
| **Local Preferences** | `shared_preferences` | Storing root folder URI, default playback speed, skip intervals |

---

## 4. Data Model (Database Schema)

### `books` Table
* `id` (String / UUID, Primary Key)
* `title` (String)
* `author` (String, Nullable — defaults to `"Unknown Author"`)
* `series` (String, Nullable — `null` if standalone)
* `series_index` (Double, Nullable — e.g., `1.0`, `2.0`, `2.5` for novellas)
* `root_uri` (String — file URI for single-file book, directory URI for multi-file book)
* `is_multi_file` (Boolean)
* `cover_path` (String, Nullable — cached local thumbnail path)
* `total_duration_ms` (Integer)
* `current_chapter_index` (Integer, Default `0`)
* `current_position_ms` (Integer, Default `0`)
* `is_finished` (Boolean, Default `false`)
* `last_played_at` (DateTime, Nullable)
* `added_at` (DateTime)

### `chapters` Table
* `id` (Integer, Primary Key Auto-increment)
* `book_id` (String, Foreign Key -> `books.id`)
* `index` (Integer — 0-based order)
* `title` (String — Chapter title from `.m4b` atom or cleaned `.mp3`/`.m4a` filename)
* `file_uri` (String — same file URI for `.m4b` chapters, individual track URI for multi-file)
* `start_ms` (Integer — `0` for multi-file tracks, exact offset for `.m4b` chapters)
* `duration_ms` (Integer)

---

## 5. Phased Implementation Roadmap

### Phase 1: Project Setup & Core Audio Engine (Days 1–3)
* Initialize Flutter project and configure Android permissions (`FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK`).
* Set up `just_audio` + `audio_service` with a basic `AudioHandler`.
* Test playback on Android device using a hardcoded `.m4b` file and a list of `.mp3` files (`ConcatenatingAudioSource`), verifying background playback and lock-screen controls.

### Phase 2: Database & Storage Access Framework Scanner (Days 4–7)
* Set up `drift` (SQLite) database with `books` and `chapters` tables.
* Implement Android `ACTION_OPEN_DOCUMENT_TREE` folder picker and persist URI permissions.
* Build the recursive folder scanner:
  * Implement natural sorting (`collection` package `compareNatural`) for multi-file folders.
  * Parse folder hierarchy (`/Series/Book` and `/Author/Series/Book`).
  * Extract `.m4b` chapters and cover art, caching thumbnails to app storage for fast scrolling.

### Phase 3: Library UI & Grouping Views (Days 8–11)
* Build **Home / Continue Listening** screen.
* Build **All Books**, **By Series**, and **By Author** tabs with search bar and sort/filter controls.
* Build **Book Detail** screen showing synopsis/metadata, chapter list with completion checkmarks, and a "Edit Metadata" dialog (to fix Series/Author names manually).

### Phase 4: Full Player UI & Polish (Days 12–14)
* Build mini-player bar docked above bottom navigation.
* Build full-screen Now Playing view with large cover art, scrubbable chapter/book timeline, playback speed selector, `-15s / +30s` jump buttons, and sleep timer.
* Add automatic position saving every 5 seconds and smart-rewind on resume.
* Test edge cases: large libraries (500+ files), deeply nested folders, missing tags, and corrupted audio files.

---

## 6. Key Edge Cases to Handle Early
* **Natural Track Sorting:** Standard alphabetical sorting puts `Track 10.mp3` before `Track 2.mp3`. Always use natural alphanumeric sorting when building chapter lists from folders.
* **SAF Performance on Large Libraries:** Reading metadata over Android's `DocumentFile` API can be slow if done one file at a time on the main thread. Run scanning inside a background Isolate / compute worker and cache extracted cover images locally.
* **M4B Chapter Seeking:** When a user taps Chapter 5 in a single `.m4b` file, seek to `chapter.start_ms` on the single audio source rather than reloading the file.
