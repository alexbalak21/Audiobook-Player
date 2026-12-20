# Feature Plan: Automatic Metadata & Cover Lookup via Book ID (ASIN / ISBN)

## 1. Overview
This feature enriches both **local audiobooks** and **Telegram-hosted audiobooks** by fetching high-resolution square cover art, exact titles, authors, narrators, synopses, and **series ordering** from free public APIs using a single **Book ID** (**ASIN** or **ISBN**).

By supplying just a Book ID in a folder name, filename, Telegram `#BOOK` caption, or the in-app "Match Book" screen, the user eliminates manual metadata tagging and ensures accurate **By Series** and **By Author** grouping.

---

## 2. Supported ID Formats & Public APIs

The metadata resolver automatically detects the ID format and routes the lookup to the appropriate public API (no API keys required):

| ID Format | Pattern Example | Primary API | Secondary Fallback | Data Retrieved |
| :--- | :--- | :--- | :--- | :--- |
| **ASIN** (10 alphanumeric chars starting with `B0`) | `B002V5D16E` | **Audnexus API** (`https://api.audnex.us/books/{asin}`) | Google Books API (Title search) | High-res square cover, Title, Authors, Narrators, **Series Name**, **Series Position**, Summary, Runtime |
| **ISBN-10 / ISBN-13** (10 or 13 digits) | `9780307277886` | **Open Library API** (`https://openlibrary.org/isbn/{isbn}.json`) | **Google Books API** (`https://www.googleapis.com/books/v1/volumes?q=isbn:{isbn}`) | Cover image (`covers.openlibrary.org`), Title, Authors, Description |
| **Manual Search Query** | `"Darkly Dreaming Dexter"` | **Google Books API** / Open Library Search | — | List of candidate matches for manual selection in UI |

### Multi-Region Support (Audnexus)
* Support configurable preferred region in Settings (`fr`, `us`, `uk`, `de`, `es`, `it`, `ca`, `au`, `jp`) via query parameter `?region=fr` (defaulting to user locale or falling back to `us` if not found in the primary region).

---

## 3. Where Book IDs Are Detected & Used

### 3.1 Local File & Folder Names
During the Storage Access Framework (SAF) folder scan, the scanner inspects folder names and filenames for a bracketed ID tag:
* **Pattern:** `\[([A-Z0-9]{10}|[0-9]{10}|[0-9]{13})\]`
* **Examples:**
  * `/audiobooks/Dexter/Dexter Book 1 [B002V5D16E].m4b`
  * `/audiobooks/Dexter/Book 2 [9780307277886]/01.mp3`
* When detected, the scanner strips `[ID]` from the display title, saves the ID to the database, and queues an asynchronous metadata fetch.

### 3.2 Telegram `#BOOK` Captions (Simplified Upload Workflow)
When uploading a book to the Telegram group, the user no longer needs to manually type Title, Author, Series, and Index if they include an `ID:` line:
```text
#BOOK
ID: B002V5D16E
Parts: 24
```
* **Hybrid Override Rule:** Any fields explicitly written in the Telegram caption (e.g., `Series: Dexter` or `Index: 1`) take priority over API values; all omitted fields (`Title`, `Author`, `Series`, `Index`, `Description`, `Cover`) are populated automatically from the API.

### 3.3 In-App "Match Book" Screen (Manual Lookup)
Inside **Book Detail -> Edit Metadata**, add a **"Match via ID or Search"** action:
* **Tab 1 — Lookup by ID:** Paste an ASIN or ISBN -> Preview fetched cover, title, author, and series -> Tap **Apply** to overwrite metadata and save the cover locally.
* **Tab 2 — Search by Title/Author:** Search by text when no ID is known, pick the matching edition from a visual list, and apply its metadata.

---

## 4. Caching, Offline Behavior & Priority Rules

### 4.1 Metadata Priority Order
1. **User Manual Edits** inside the app (locked from accidental overwrite during future rescans).
2. **Explicit Telegram `#BOOK` Caption Fields** (if provided).
3. **Public API Lookup (`ASIN` / `ISBN`)** cached locally in SQLite.
4. **Embedded File Tags (ID3 / `.m4b` atoms)** & **Folder Hierarchy** (`/Author/Series/Book`).

### 4.2 Local Cover & Data Caching
* **Offline-First:** Once fetched, all JSON metadata is stored in the local `books` SQLite table, and cover art is downloaded and cached inside the app's local `covers/{book_id}.jpg` directory so the library loads instantaneously offline.
* **Retry Queue:** If a scan runs while the device is offline, books with an unresolved `external_id` are flagged (`metadata_sync_status = 'pending'`) and automatically fetched the next time internet connectivity is available.

---

## 5. Database Schema Extensions

Add the following columns to the `books` table (extending `plan.md` and `telegram_feature_plan.md`):

* `external_id` (String, Nullable — stores the detected ASIN or ISBN)
* `external_id_type` (Enum, Nullable: `'asin'`, `'isbn'`)
* `narrator` (String, Nullable — populated from Audnexus)
* `description` (String, Nullable — book synopsis)
* `metadata_sync_status` (Enum: `'none'`, `'pending'`, `'synced'`, `'failed'`)
* `is_metadata_locked` (Boolean, Default `false` — prevents rescans from overwriting user-edited fields)

---

## 6. Implementation Steps

1. **ID Detector Utility:** Write a regex helper in Dart to classify strings into `ASIN` (`^B0[A-Z0-9]{8}$`), `ISBN-10` (`^\d{9}[\dX]$`), or `ISBN-13` (`^(978|979)\d{10}$`), and extract bracketed `[ID]` tags from filenames/captions.
2. **Metadata Repository (`dio` / `http`):**
   * Implement `AudnexusClient` (`GET https://api.audnex.us/books/{asin}?region={region}`).
   * Implement `OpenLibraryClient` (`GET https://openlibrary.org/isbn/{isbn}.json`) + cover downloader (`https://covers.openlibrary.org/b/isbn/{isbn}-L.jpg`).
   * Normalize both responses into a unified `BookMetadataResult` model.
3. **Background Sync Worker:** Hook the metadata lookup into both the local folder scanner and the Telegram `#BOOK` parser so lookups run asynchronously without blocking UI scrolling.
4. **UI Integration:**
   * Display `Narrator` and `Synopsis` on the **Book Detail** screen.
   * Build the **"Match Book"** bottom sheet in Edit Metadata for one-tap ASIN/ISBN matching.
   * Add a **Preferred Metadata Region** selector (e.g., France `fr`, US `us`, UK `uk`) in Settings.
