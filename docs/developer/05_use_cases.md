# Froggy Calls — Use Case Document

**Document Version:** 1.3  
**Status:** Updated Baseline (512 MB File Limit, Phase 5 macOS/Linux)  
**Target Repository Path:** `docs/developer/05_use_cases.md`

---

## 5.1 Actors & Personas

| Actor | Type | Description & Goals |
| :--- | :--- | :--- |
| **Biologist Researcher** | Primary Human Actor | Field ecologist or amphibian researcher (non-engineer) who imports raw field recordings, reviews highlighted frog calls, builds/maintains their local frog species catalog, verifies detections, and exports clean datasets for R, Excel, or GIS. |
| **Software Contributor** | Secondary Human Actor | Open-source developer or future legacy maintainer who clones the repository, runs automated QA gates, or integrates new analysis engines via `AudioAnalysisPort`. |
| **Audio Analysis Engine** | System Actor | Pluggable backend service implementing `AudioAnalysisPort` (ships as `MockAudioAnalysisAdapter` in v1.0; extensible to local HTTP/REST or ML models in v2.0). |
| **Community Reviewer** | Future Human Actor (Phase 3) | Peer biologist or citizen scientist participating in online verification of `UNKNOWN_FROG` vocalizations and shared Species Pack curation. |

---

## 5.2 Use Case Summary Matrix

| ID | Use Case Name | Primary Actor | Target Release | Linked Requirements |
| :--- | :--- | :--- | :--- | :--- |
| **UC-01** | Import Field Audio & Attach Metadata | Biologist Researcher | v1.0 (Phase 2) | `FR-01`, `FR-02`, `FR-10` |
| **UC-02** | Analyze Recording & Review Call Highlights | Biologist Researcher | v1.0 (Phase 2) | `FR-03`, `FR-04`, `FR-05`, `FR-08`, `FR-09` |
| **UC-03** | Inspect BirdNET-Style Species Profile | Biologist Researcher | v1.0 (Phase 2) | `FR-06`, `FR-10` |
| **UC-04** | Verify, Re-Label, or Tag Unknown Calls | Biologist Researcher | v1.0 (Phase 2) | `FR-07`, `FR-10` |
| **UC-05** | Export Research Data & Backup Workspace (`.zip`) | Biologist Researcher | v1.0 (Phase 2) | `FR-10`, `FR-11`, `FR-16` |
| **UC-06** | Consult Offline In-App User Guide | Biologist Researcher | v1.0 (Phase 2) | `FR-12` |
| **UC-07** | Manually Build, Edit, or Archive a Frog Species Profile | Biologist Researcher | v1.0 (Phase 2) | `FR-10`, `FR-14` |
| **UC-08** | Import or Export a Standardized Species Pack (`.frogpack.zip` / CSV) | Biologist Researcher | v1.0 (Phase 2) | `FR-10`, `FR-15` |
| **UC-09** | Onboard to Legacy Repo & Pass QA Gates | Software Contributor | v0.1 (Phase 1) | `NFR` (Maintainability & QA) |
| **UC-10** | Plug In a Custom Audio-Matching Engine | Software Contributor | v1.0 (Phase 2) | `FR-08`, `FR-09` |
| **UC-11** | Toggle Online Mode, Share Unknown Calls & Curate Packs | Biologist Researcher | v1.5 (Phase 3) | `FR-13`, `FR-17` |
| **UC-12** | Run Automated ML Model & Tune Thresholds | Biologist Researcher | v2.0 (Phase 4) | `FR-18` |
| **UC-13** | Capture Field Audio with Auto-GPS on Mobile | Biologist Researcher | v3.0 (Phase 6) | `FR-20` |

---

## 5.3 Core Biologist Workflows (v1.0 Offline Desktop MVP — Windows-First)

### UC-01: Import Field Audio & Attach Metadata
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `Library & Recordings Dashboard` -> `Modal A: Import & Metadata Dialog`
*   **Preconditions:** Application is launched in Offline Mode; local SQLite database is initialized.
*   **Trigger:** Researcher drags audio files (WAV, MP3, FLAC, OGG) onto the Library dropzone or clicks **Import Files**.

**Main Success Scenario:**
1. System validates file formats and checks that each file is **512 MB or smaller**, reading basic audio headers (duration, sample rate, embedded timestamps, and GPS tags if present) on a background thread.
2. System opens **Modal A: Import & Metadata Dialog** pre-populated with extracted metadata.
3. Researcher enters or edits monitoring site name, GPS coordinates, recording date, and habitat notes.
4. Researcher clicks **Save & Add to Library** (or **Save & Analyze Now**).
5. System generates a UUIDv4 record, saves the file reference and metadata to SQLite with `sync_status = local_only`, and displays the recording in the Library table.

**Alternative & Exception Flows:**
*   **A1 (Unsupported or Corrupted File):** System skips the invalid file, displays a plain-language warning naming the file, and allows valid files in the batch to proceed.
*   **A2 (Oversized File > 512 MB):** System rejects the oversized file before loading it into memory, displays a friendly notice explaining the 512 MB limit, and provides a one-click button (**"How to Split Large Files in Audacity"**) that opens the step-by-step tutorial in `01_AUDIO_PREP.md` via the In-App User Guide.

### UC-02: Analyze Recording & Review Call Highlights
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `Library & Recordings Dashboard` -> `Analysis Workspace`
*   **Preconditions:** At least one recording exists in the Library; an `AudioAnalysisPort` adapter (default: `MockAudioAnalysisAdapter`) is active.
*   **Trigger:** Researcher opens a recording and clicks **Run Analysis**.

**Main Success Scenario:**
1. System sends a standardized `v1.0` request payload to `AudioAnalysisPort` on a background thread.
2. Analysis Engine returns detected segments classified as `KNOWN` (mapped via canonical `scientific_name` / `gbif_taxon_key`) or `UNKNOWN_FROG`.
3. System stores segments in SQLite and opens the **Analysis Workspace**.
4. System computes and renders the synchronized **Waveform** and **Spectrogram** in a background Dart Isolate, overlaying color-coded highlight boxes (**Green = Known**, **Amber = Unknown**).
5. Researcher uses the filterable **Segment Jump List** to jump directly to each highlighted call without listening to silence.

**Alternative & Exception Flows:**
*   **A1 (Zero Detections / Silence):** System displays a clear banner (*"No frog calls detected in this recording"*) while still allowing manual spectrogram inspection.
*   **A2 (Engine Timeout or Error):** System logs the technical error, notifies the user in plain language, and offers to switch back to the offline Mock Engine.

### UC-03: Inspect BirdNET-Style Species Profile
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `Analysis Workspace` -> `Species Detail Side Drawer` -> `Species Guide & Editable Catalog`
*   **Preconditions:** Local SQLite database contains the species record.
*   **Trigger:** Researcher clicks a **Known** frog call highlight in the Workspace or selects a frog from the **Species Guide**.

**Main Success Scenario:**
1. System opens the **Species Detail Side Drawer** showing reference photo, common/scientific name, confidence score, and call frequency range (Hz/kHz).
2. Researcher clicks **View Full Profile** to open the **Species Guide & Editable Catalog**.
3. System displays expanded ecological stats, habitat notes, geolocation distribution summary, and exemplar reference call audio (loaded from managed `media/`).

### UC-04: Verify, Re-Label, or Tag Unknown Calls
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `Analysis Workspace` -> `Modal B: Verify & Re-Label Call Modal`
*   **Preconditions:** Recording has been analyzed and opened in the Analysis Workspace.
*   **Trigger:** Researcher clicks a highlighted segment and selects **Verify / Edit**.

**Main Success Scenario:**
1. System opens **Modal B: Verify & Re-Label Call Modal**.
2. Researcher chooses to **Confirm**, **Re-Label** (from local catalog), **Tag as Unknown Frog** (with field notes), or **Reject (False Positive)**.
3. Researcher clicks **Save**; system updates SQLite (`updated_at`, verification status) and refreshes Workspace and Library badges immediately.

**Alternative Flow:**
*   **A1 (Missing Species — Promote Unknown):** If the researcher recognizes an `UNKNOWN_FROG` call as a species not yet in their local catalog, they click **Promote Unknown to New Species**, launching **UC-07 (Modal D)** pre-filled with the segment's frequency band and clipped audio as the exemplar call.

### UC-05: Export Research Data & Backup Workspace (`.zip`)
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `Library` or `Workspace` -> `Modal C: Data Export Modal` / `Settings` -> `Backup Workspace`
*   **Main Success Scenario (Detection Export):** Researcher selects scope (current recording vs. library), filter (Verified Only vs. All), and format (**CSV** for R/Excel/GIS or **JSON**); system writes the file on a background thread.
*   **Alternative Flow (Full Workspace Backup — `FR-16`):** In **Settings**, researcher clicks **Backup Workspace (`.zip`)**; system safely archives both the `.sqlite` database and the managed `media/` directory into a single portable `.zip` file.

### UC-06: Consult Offline In-App User Guide
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `In-App Biologist User Guide`
*   **Main Success Scenario:** Researcher clicks **Help** in the Navigation Rail (or follows an in-app link such as the Audacity splitting tutorial) to browse bundled, jargon-free Markdown guides or export `Froggy_Calls_User_Guide.pdf` offline.

### UC-07: Manually Build, Edit, or Archive a Frog Species Profile
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `Species Guide & Editable Catalog` (or `Modal B`) -> `Modal D: Species Profile Editor`
*   **Preconditions:** Application is running offline; managed local `media/` folder is writable.
*   **Trigger:** Researcher clicks **+ New Species Profile**, **Edit**, or **Promote Unknown to New Species** from Modal B.

**Main Success Scenario:**
1. System opens **Modal D: Species Profile Editor** (pre-filled with frequency bounds and exemplar audio clip if launched via Promote-from-Unknown).
2. Researcher enters `scientific_name` (required), common name(s), taxonomic family, expected call frequency band (low/high Hz), habitat/region notes, and optional external taxon keys (GBIF / AmphibiaWeb ID).
3. Researcher attaches one or more reference photos and/or exemplar call audio clips via the OS file picker.
4. Researcher clicks **Save Species**.
5. System copies attached media into the app-managed `media/` folder, assigns a UUIDv4 primary key, saves the species record to SQLite with `source = user_created`, and makes the species immediately available in the Species Guide and Re-Label picker.

**Alternative & Exception Flows:**
*   **A1 (Duplicate Scientific Name):** If a species with the same normalized `scientific_name` already exists, the system warns the researcher and offers to open the existing profile for editing instead of creating a duplicate.
*   **A2 (Archiving a Linked Species):** If a researcher chooses **Archive Species** on an entry linked to existing audio detections, the system sets `is_archived = true` rather than hard-deleting it, hiding it from active pickers while preserving historical research annotations.

### UC-08: Import or Export a Standardized Species Pack (`.frogpack.zip` / CSV)
*   **Primary Actor:** Biologist Researcher
*   **Screens Involved:** `Species Guide & Editable Catalog` -> `Modal E: Species Pack Import/Export Wizard`
*   **Preconditions:** Researcher has a `.frogpack.zip` archive or a filled `species_template.csv` (or wants to share their local catalog).
*   **Trigger:** Researcher clicks **Import / Export Species Pack** in the Species Guide toolbar.

**Main Success Scenario (Import):**
1. Researcher selects **Import Species Pack** and chooses a `.frogpack.zip` or `species.csv` file.
2. System validates the archive/CSV on a background Isolate against `SPECIES_PACK_SPEC.md`, checking required fields, media file references, and taxonomic matches (`scientific_name` / GBIF / AmphibiaWeb IDs).
3. System displays an **Import Preview Summary** (e.g., *"8 new species, 2 existing matches, 0 warnings"*) and lets the researcher choose a conflict rule: **Skip Existing**, **Update Empty Fields Only**, or **Overwrite Existing**.
4. Researcher clicks **Confirm Import**.
5. System extracts valid media into the managed `media/` directory, upserts species records into SQLite, and displays a completion summary.

**Alternative & Exception Flows:**
*   **A1 (Exporting a Shareable Pack):** Researcher selects **Export Species Pack**, picks specific species or their entire regional catalog, adds pack metadata (region, author, license), and exports a self-contained `.frogpack.zip` bundling `manifest.json`, `species.json`, and `media/`.
*   **A2 (Downloading CSV Template):** Researcher clicks **Download Blank CSV Template** to save `species_template.csv` for editing in Excel or R.
*   **A3 (Malformed Archive or Missing Media):** If a `.frogpack.zip` has invalid JSON/CSV rows or missing image paths, the system highlights the exact row/filename warnings in the preview, allowing the researcher to cancel or import only valid records.

---

## 5.4 Developer & Legacy Maintainer Workflows (v0.1 – v1.0)

### UC-09: Onboard to Legacy Repository & Pass QA Gates
*   **Primary Actor:** Software Contributor
*   **Main Success Scenario:** Contributor clones the repo, installs recommended VS Code plugins via `.vscode/extensions.json`, reads `ARCHITECTURE.md`, `API_CONTRACT.md`, and `SPECIES_PACK_SPEC.md`, and runs `flutter analyze` and `flutter test` (passing unit, widget, and `sample_species_pack.zip` tests locally and in GitHub Actions PR CI).

### UC-10: Plug In a Custom Audio-Matching Engine
*   **Primary Actor:** Software Contributor
*   **Screens Involved:** `Settings & Engine Config` -> `Audio-Matching Port Config Modal`
*   **Main Success Scenario:** Contributor runs a local HTTP/REST analysis server conforming to `API_CONTRACT.md`, switches `AudioAnalysisPort` to `Local HTTP Adapter` in Settings, verifies contract version `1.0` via **Test Connection**, and runs analysis on `sample_data/`; detections resolve automatically against the local catalog via `scientific_name` / `gbif_taxon_key`.

---

## 5.5 Future Phase Use Cases (Phases 3–6 Roadmap Previews)

*   **UC-11: Toggle Online Mode, Share Unknown Calls & Curate Packs (`v1.5` — Phase 3):** Biologist enables **Online / Community Mode**, syncs UUID-keyed records to the cloud, submits anonymized `UNKNOWN_FROG` clips to the Community Review Queue, and publishes or downloads versioned regional `.frogpack.zip` catalogs.
*   **UC-12: Run Automated ML Model & Tune Thresholds (`v2.0` — Phase 4):** Biologist selects a community-benchmarked ONNX/TFLite or local Python ML model in the **ML Model Manager**, adjusts confidence sliders, and runs automated batch tagging mapped to canonical scientific names.
*   **UC-13: Capture Field Audio with Auto-GPS on Mobile (`v3.0` — Phase 6):** Biologist uses the Flutter mobile companion in a zero-connectivity wetland to record live frog calls with automatic GPS tagging and syncs the offline field queue to their Desktop Library or Community Hub.