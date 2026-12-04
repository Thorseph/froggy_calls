# Froggy Calls — Software Requirements Specification (SRS)

**Document Version:** 1.4  
**Status:** Updated Baseline (Windows-First v1.0, 512 MB File Limit, Phase 5 macOS/Linux, Runtime Data/Logs Path)  
**Target Repository Path:** `docs/developer/01_requirements.md`

---

## 1.1 Project Overview & Scope

**Froggy Calls** is an open-source, cross-platform application built in Flutter, modeled after BirdNET's user interface and workflow, adapted for amphibian bioacoustics. Users manually import field audio recordings to isolate and identify frog vocalizations—both known species and unknown calls—significantly reducing the time spent manually parsing raw field audio.

Because amphibian diversity spans thousands of species and regional call dialects, **Froggy Calls** is designed as an extensible research database: biologists can manually construct and edit frog species profiles in-app, promote unknown calls into new species entries, and import/export standardized **Species Packs** (`.frogpack.zip` or CSV).

The project is engineered from day one as a **legacy-ready open-source project**: clear documentation, modular architecture, and strict quality gates ensure that future engineers and researchers can pick up the codebase and extend it effortlessly.

### Scope by Milestone
*   **Phase 1 (`v0.1` — Legacy & Open-Source Foundation):** Public repository governance, architecture documentation, API port and Species Pack specifications, structured GitHub Issue/PR templates, automated CI/QA pipelines, sample test audio + sample species pack, and a starter Flutter desktop shell.
*   **Phase 2 (`v1.0` — Offline Desktop MVP, Windows-First):** Local Windows desktop execution (keeping Flutter business logic platform-agnostic for Phase 5), manual audio file submission (up to **512 MB** per file with an Audacity splitting guide for larger recordings), waveform/spectrogram review, known/unknown call highlighting, BirdNET-style species cards, **In-App Species Profile Builder**, **`.frogpack.zip` / CSV Species Pack Import & Export**, local SQLite + managed media persistence, local rotating logs, full workspace `.zip` backups, a decoupled API port running a mock audio-matching engine, and a non-technical Biologist User Guide.
*   **Future Phases (Architected in `v1.0`, Activated Later):**
    *   **Phase 3 (`v1.5`):** Toggleable Online Mode, cloud sync, community-driven verification of unknown frog calls, and community-curated Species Pack repositories.
    *   **Phase 4 (`v2.0`):** Automated amphibian ML audio-matching engines connected via the pre-built API port and mapped to the canonical taxon registry.
    *   **Phase 5 (`v2.5`):** Cross-Platform Desktop Expansion (**macOS & Linux** native builds, installers, and OS-specific QA).
    *   **Phase 6 (`v3.0`):** Mobile (iOS/Android) field recording and tagging expansion.

---

## 1.2 Functional Requirements

| ID | Category | Requirement | Target Release |
| :--- | :--- | :--- | :--- |
| **FR-01** | Audio Ingestion & Size Limit | Import single or batch audio files (WAV, MP3, FLAC, OGG) via native file picker or drag-and-drop. Enforce a **512 MB per-file limit** in v1.0; if a file exceeds 512 MB, display a friendly plain-language notice with a direct link to the **Audacity Audio-Splitting Tutorial** in the In-App User Guide. | v1.0 (Must-Have) |
| **FR-02** | Metadata Parsing | Extract recording timestamps and embedded GPS coordinates when present; allow manual entry or editing of location, date, recorder hardware, and habitat notes. | v1.0 (Must-Have) |
| **FR-03** | Audio Visualization | Render an interactive waveform and spectrogram timeline with zoom, pan, play/pause, scrubbing, and playback speed controls. | v1.0 (Must-Have) |
| **FR-04** | Call Highlighting | Overlay color-coded highlight regions on the audio timeline distinguishing **Known Frog Calls** and **Unknown / Unclassified Calls**. | v1.0 (Must-Have) |
| **FR-05** | Segment Navigation | Provide a filterable list of detected segments (by known/unknown status, species, confidence, or frequency band) so users can jump directly to each call without listening to silence. | v1.0 (Must-Have) |
| **FR-06** | Species Profiles | Display a BirdNET-style detail view for identified species: reference photo, common and scientific name, confidence score, call frequency statistics, local geolocation distribution info, and optional reference call audio. | v1.0 (Must-Have) |
| **FR-07** | Manual Verification | Allow researchers to confirm, reject, re-label, or annotate detected segments (including tagging "Unknown" calls for future community or expert review). | v1.0 (Must-Have) |
| **FR-08** | Audio-Matcher Port | Route all audio analysis requests through an abstract interface (`AudioAnalysisPort`) supporting swappable engines via local HTTP/REST, gRPC, or CLI subprocess without altering UI code. | v1.0 (Must-Have) |
| **FR-09** | Mock Analysis Engine | Ship a built-in mock adapter implementing `AudioAnalysisPort` that returns deterministic sample detections (known and unknown) to validate UI and QA workflows prior to ML integration. | v1.0 (Must-Have) |
| **FR-10** | Local Persistence | Store imported file references, analysis results, user annotations, and the species reference catalog in a local offline SQLite database, with user-added photos and reference audio stored in a managed local `media/` directory under `%LOCALAPPDATA%\FroggyCalls\` on Windows. | v1.0 (Must-Have) |
| **FR-11** | Data Export | Export verified detections and recording metadata to CSV and JSON formats compatible with Excel, R, Python, and GIS tools. | v1.0 (Must-Have) |
| **FR-12** | In-App Help & User Guide | Provide accessible, jargon-free documentation for biologist researchers inside the app (and as an offline PDF bundled with releases), including a step-by-step **Audacity tutorial** for splitting recordings over 512 MB. | v1.0 (Must-Have) |
| **FR-13** | Online Mode Toggle | Provide an architectural feature flag and settings toggle ("Offline Mode" vs. "Online / Community Mode") stubbed in v1.0 and backed by a sync-ready data repository layer. | v1.0 (Scaffold) / v1.5 (Active) |
| **FR-14** | Species Profile CRUD & Archive | Allow biologists to manually create, edit, and archive frog species profiles in-app (scientific name, common names, frequency band, habitat/region notes, reference photos, exemplar audio), including a **"Create New Species from Segment"** shortcut when reviewing `UNKNOWN_FROG` calls. Species linked to existing detections must be archived rather than hard-deleted. | v1.0 (Must-Have) |
| **FR-15** | Standardized Species Pack Import/Export | Support importing and exporting standardized **Species Packs** (`.frogpack.zip` bundling `manifest.json`, `species.json` or `species.csv`, and `media/` assets) as well as downloadable blank CSV templates (`species_template.csv`), with pre-import validation, taxonomic deduplication (`scientific_name` / GBIF / AmphibiaWeb IDs), and conflict-resolution rules (Skip, Update Empty, Overwrite). | v1.0 (Must-Have) |
| **FR-16** | Full Workspace Backup & Diagnostics | Provide a one-click **"Backup Workspace (`.zip`)"** action in Settings that safely bundles the local `.sqlite` database and managed `media/` directory into a single portable archive, plus an **"Open Logs Folder"** action exposing rotating local error logs (`%LOCALAPPDATA%\FroggyCalls\logs\`) for bug reporting. | v1.0 (Must-Have) |
| **FR-17** | Community Validation & Shared Packs | Sync verified observations, unknown call clips, and community-curated `.frogpack.zip` catalogs to a shared cloud backend when Online Mode is enabled. | v1.5 (Future) |
| **FR-18** | Live ML Engine Selection | Allow users to select, configure, and adjust confidence thresholds for real amphibian ML models plugged into `AudioAnalysisPort`, mapping model outputs to canonical scientific names/taxon IDs. | v2.0 (Future) |
| **FR-19** | macOS & Linux Desktop Support | Package, verify, and distribute native macOS and Linux desktop builds with full feature parity to Windows. | v2.5 (Future) |
| **FR-20** | Mobile Field Capture | Support live microphone recording, automatic GPS tagging, and offline field-queue synchronization on iOS and Android devices. | v3.0 (Future) |

---

## 1.3 Non-Functional Requirements

*   **Performance & Responsiveness:** Audio decoding, Fast Fourier Transform (FFT) spectrogram computation, database I/O, `.frogpack.zip` extraction, and API calls must execute off the main UI thread (via Dart Isolates or background processes) using chunked/windowed decoding so the desktop UI maintains 60 FPS up to the **512 MB (~95-minute mono WAV)** file limit.
*   **Offline-First Reliability:** Every v1.0 feature—including species catalog creation, pack import/export, and workspace backups—must operate with zero internet connectivity.
*   **Online-Ready & Taxonomically Safe Schema:** All database records must use client-generated UUIDv4 primary keys alongside `created_at`, `updated_at`, and `sync_status` fields from Day 1. Species records must additionally store normalized `scientific_name` and optional external taxon keys (`gbif_taxon_key`, `amphibiaweb_id`) to prevent duplicate species when merging packs or syncing in Phase 3.
*   **Archival Data Longevity & Runtime Storage:** On Windows, runtime data resides in `%LOCALAPPDATA%\FroggyCalls\` (`froggy_calls.sqlite`, `media/`, and rotating `logs/`). Binary media live in the relative-path `media/` folder to avoid SQLite BLOB bloat, and both `.sqlite` and `media/` are exportable together in a single portable `.zip` backup.
*   **Cross-Platform Portability:** Although `v1.0` through `v2.0` ship Windows-first to expedite delivery, all core UI and domain logic must remain platform-agnostic, isolating OS-specific file paths and subprocess calls behind dedicated adapters to ensure a smooth Phase 5 (`v2.5`) rollout on macOS and Linux.
*   **Legacy Maintainability & Quality Assurance:** The codebase must enforce strict static analysis (`flutter_lints` / `very_good_analysis`), clean layered architecture (UI / Domain / Data), automated CI gates on every Pull Request, minimum 80% unit test coverage on business logic and API adapters, and clear separation between developer docs and biologist user guides.