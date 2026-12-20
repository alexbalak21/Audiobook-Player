# Feature Plan: Telegram Group Cloud Sync & Download

## 1. Overview & Architecture Decision
This feature turns your private Telegram Group into a personal cloud library (supporting files up to **2 GB** per file on standard accounts, or **4 GB** with Telegram Premium). The app will connect to your Telegram account/group, index your uploaded audiobooks, display them alongside your local books, and allow **downloading for offline playback** or **streaming** directly.

### Why TDLib (User Client) vs. Telegram Bot API?
| Approach | Max Download Size | Can Read Past Group History? | Verdict |
| :--- | :--- | :--- | :--- |
| **Telegram Bot API** | **20 MB max** (strict limit) | Only messages sent *after* the bot joined | **Not suitable** for audiobooks |
| **TDLib (Telegram Database Library)** | **2 GB / 4 GB** (full limit) | **Yes** — full message history & search | **Recommended** |

**Technical Choice:** Use **TDLib** (via Flutter wrapper such as `tdlib` / `flutter_tdlib` or a lightweight native Kotlin/Swift platform channel wrapping official `libtdjson`). Users authenticate once with their phone number + 2FA code inside the app's Settings screen.

---

## 2. How to Upload Audiobooks to Telegram (Upload Convention)
Because Telegram groups are a flat chronological stream of messages (unlike nested folders on a hard drive), your app needs clear boundaries to know **where a multi-file book starts, where it ends, and which series/author it belongs to**.

Use the following **3 simple rules** when uploading to your Telegram group:

### Rule 1: Use Telegram "Topics" (Forum Mode) — *Best for Series / Authors*
Enable **Topics** in your Telegram Group settings (`Group Info > Edit > Topics`).
* Create one **Topic** per Series or Author (e.g., Topic: `Dexter`, Topic: `Stephen King`, Topic: `Standalone Books`).
* Telegram natively assigns every message in a Topic a `message_thread_id`. Your app will automatically know that everything posted inside the `Dexter` topic belongs to `series = "Dexter"`.

### Rule 2: Wrap Multi-File Books with a Header Caption (or Album)
When uploading a book split into 10–30 `.mp3`/`.m4a` files:

* **Method A — Structured Caption on the First File (Recommended):**
  Attach a simple tag block to the **first file** (or send a text message immediately before uploading the batch):
  ```text
  #BOOK
  Title: Dexter Book 1 - Darkly Dreaming Dexter
  Author: Jeff Lindsay
  Series: Dexter
  Index: 1
  Parts: 24
  ```
  * **How the app knows Start & End:**
    1. `#BOOK` with `Parts: 24` tells the scanner: *"Start a new book here and collect the next 24 audio files in this topic as Chapters 1–24."*
    2. Even if `Parts:` is omitted, the app collects consecutive audio messages in that Topic until it hits the next `#BOOK` header (or a `#END` tag).

* **Method B — Single-File Audiobook (`.m4b`):**
  Simply upload `some_book.m4b` directly into the Topic (with optional caption `#BOOK | Author: ... | Index: 2`). Since it is a single `.m4b` file, the app treats it as one complete book automatically.

### Rule 3: Consistent File Naming for Track Order
Telegram uploads can occasionally finish out of order if uploaded concurrently.
* Name multi-part files with zero-padded numbers (`01 - Chapter 1.mp3`, `02 - Chapter 2.mp3` ... `24 - Chapter 24.mp3`).
* Your app will sort the collected parts using **natural alphanumeric sorting** (`compareNatural`) rather than relying strictly on Telegram message timestamps.

---

## 3. App Functional Specifications

### 3.1 Telegram Connection & Sync
* **Authentication Flow:** Phone number input -> SMS/Telegram verification code -> Optional Cloud Password (2FA). Session is cached locally by TDLib.
* **Group & Topic Picker:** List the user's groups; user selects their Audiobook Group. App fetches all Topics (`getForumTopics`) and maps them to Series/Authors.
* **Incremental Message Sync:**
  * Fetch message history per Topic (`getChatHistory`).
  * Parse `#BOOK` headers, embedded audio metadata (`performer`, `title`, `duration`), and album cover thumbnails (`thumbnail` field in TDLib `messageAudio`/`messageDocument`).
  * Store metadata in the local SQLite database immediately so the user can browse the full Telegram catalog without downloading gigabytes of audio first.

### 3.2 Unified Library & Download Manager
* **Unified View:** Books appear in **All Books**, **By Series**, and **By Author** with a small status badge:
  * **Cloud Icon:** Available on Telegram (not yet downloaded).
  * **Progress Ring:** Currently downloading (`X%`).
  * **Checkmark / Offline Icon:** Downloaded locally and ready for offline playback.
* **Smart Batch Download:**
  * Tapping "Download Book" queues all parts (e.g., all 24 `.mp3` files or the single 800 MB `.m4b`) into a sequential download queue using TDLib's `downloadFile`.
  * Files are saved into the app's local managed directory: `/audiobooks_cache/{book_id}/01.mp3`, `02.mp3`, etc., seamlessly reusing the existing local `just_audio` playback engine.
* **Storage Management:**
  * Option to "Delete Local Download" after finishing a book (keeps progress and Telegram cloud reference intact so it can be re-downloaded anytime).
  * Optional "Auto-download next chapter" while streaming.

---

## 4. Database Schema Extensions (Extending `plan.md`)

Add the following columns to your existing SQLite tables so local and Telegram books share the exact same UI and player:

### Updates to `books` Table
* `source_type` (Enum: `'local'`, `'telegram'`)
* `telegram_chat_id` (Integer, Nullable)
* `telegram_topic_id` (Integer, Nullable — maps to Forum Topic)
* `telegram_header_msg_id` (Integer, Nullable)
* `download_status` (Enum: `'not_downloaded'`, `'queued'`, `'downloading'`, `'downloaded'`)
* `total_size_bytes` (Integer)

### Updates to `chapters` Table
* `telegram_file_id` (String / Remote File ID, Nullable — persistent across sessions)
* `local_file_path` (String, Nullable — populated once downloaded)
* `file_size_bytes` (Integer)

---

## 5. Implementation Roadmap (Version 2.0)

### Step 1: TDLib Integration & Auth UI (Days 1–3)
* Obtain `api_id` and `api_hash` from [my.telegram.org](https://my.telegram.org).
* Integrate TDLib into Flutter and build the Login screen + Group selector in Settings.

### Step 2: Topic & `#BOOK` Parser Engine (Days 4–6)
* Implement Topic fetcher to map Telegram Forum Topics to Series/Author groups.
* Write the parser that scans message history, detects `#BOOK` headers + `Parts: N` boundaries, extracts audio durations/thumbnails, and populates the SQLite `books` and `chapters` tables.

### Step 3: Download Queue & Storage Manager (Days 7–9)
* Build a background download manager wrapping TDLib's `downloadFile` API with pause/resume/cancel support and progress streams (`Riverpod`).
* Save completed files to `/audiobooks_cache/{book_id}/` and link them to `just_audio`.

### Step 4: UI Integration & Streaming Fallback (Days 10–12)
* Add Cloud/Downloaded filter chips and download progress indicators to book cards and the Book Detail chapter list.
* Add "Remove Local Files" button in Book Details to free up phone storage while keeping the book in the cloud library.

---

## 6. Key Caveats & Best Practices
* **Upload as "Audio" vs "File/Document":** On Telegram, uploading `.mp3`/`.m4a` as standard Audio preserves duration and title metadata in TDLib (`messageAudio`), whereas `.m4b` files are uploaded as Documents (`messageDocument`). Ensure your parser handles both `messageAudio` and `messageDocument` (checking file extensions `.m4b`, `.m4a`, `.mp3`).
* **TDLib `file_id` Volatility:** In TDLib, local integer `file.id` can change across cache clears, whereas `file.remote.id` (`remote_file_id`) is permanent. Always store `remote_file_id` in your SQLite database and resolve it via `getRemoteFile` before downloading.
* **Rate Limits:** When initially indexing a large Telegram group (e.g., 1,000+ messages), throttle `getChatHistory` requests slightly (e.g., 100 messages every 300ms) to avoid Telegram flood-wait limits.
