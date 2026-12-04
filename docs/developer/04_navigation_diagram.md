# Froggy Calls — Navigation Diagram & Screen Hierarchy

**Document Version:** 1.4  
**Status:** Updated Baseline (Windows-First Core, 512 MB Limit, Phase 5 macOS/Linux, Design Paths & Logs)  
**Target Repository Path:** `docs/developer/04_navigation_diagram.md`

---

## 4.1 Navigation Architecture Overview

**Froggy Calls** uses a **persistent Desktop Navigation Rail** (left sidebar) paired with a dynamic main workspace canvas. This layout is modeled after desktop bioacoustics tools and BirdNET's clean visual hierarchy, allowing biologist researchers to move rapidly between their audio library, spectrogram analysis, and an editable frog species catalog without losing context.

### Core Navigation Principles
*   **Always-Visible Context:** A top status bar displays the active recording (when in the Workspace), the currently selected Audio-Matching Engine (e.g., `Mock Engine v0.1`), and the connection state (`Offline Mode`).
*   **Minimal Click Depth:** Every primary v1.0 workflow (importing audio, jumping to a highlighted call, creating/importing frog profiles, exporting CSV) is reachable within 1–2 clicks from the main shell.
*   **Phase 6 Mobile Readiness:** Because navigation is structured around primary top-level destinations, the Desktop Navigation Rail can cleanly collapse into a **Bottom Navigation Bar** on iOS and Android in Phase 6 without altering underlying routes.

---

## 4.2 Master Navigation Diagram

Solid lines and boxes represent **Phase 2 (`v1.0` Offline Desktop MVP — Windows-First)** screens and modals (expanded natively to macOS & Linux in **Phase 5 / `v2.5`** with identical navigation). Dashed boxes and dotted arrows represent **future phase extensions (`v1.5`–`v3.0`)** that slot directly into the existing navigation shell.

```mermaid
flowchart TD
    Shell["App Launch & Persistent Navigation Rail<br/>(v1.0 Windows Desktop Shell; macOS & Linux in Phase 5 v2.5; Offline SQLite + Media)"]

    Library["1. Library & Recordings Dashboard<br/>(FR-01, FR-02 — Drag-and-drop up to 512 MB WAV/MP3/FLAC/OGG, batch list)"]
    Workspace["2. Analysis Workspace<br/>(FR-03–05, FR-07 — Waveform & Spectrogram, Known/Unknown Highlights)"]
    Species["3. Species Guide & Editable Catalog<br/>(FR-06, FR-14, FR-15 — BirdNET-style frog profiles, photos, stats, catalog tools)"]
    Settings["4. Settings & Engine Config<br/>(FR-08, FR-09, FR-13, FR-16 — AudioAnalysisPort, Mode toggle, Backup & Logs)"]
    Guide["5. In-App Biologist User Guide<br/>(FR-12 — Offline Quickstart, Audacity splitting tutorial, Species Pack & CSV/R help)"]

    ImportModal(["Modal A: Import & Metadata Dialog<br/>(512 MB Check, Timestamp, GPS, Habitat Notes)"])
    VerifyModal(["Modal B: Verify & Re-Label Call Modal<br/>(Confirm, Reject, Tag Unknown Frog, Notes)"])
    ExportModal(["Modal C: Data Export Modal — CSV / JSON<br/>(R, Excel, GIS formats; FR-11)"])
    SpeciesEditor(["Modal D: Species Profile Editor<br/>(FR-14 — Create/Edit/Archive Frog, Photos, Exemplar Audio)"])
    PackWizard(["Modal E: Species Pack Import/Export Wizard<br/>(FR-15 — .frogpack.zip / CSV, Deduplication & Conflict Preview)"])

    Community["Phase 3 (v1.5): Community & Cloud Sync Hub<br/>(FR-13, FR-17 — Online Toggle, peer verification, shared Species Packs)"]
    MLManager["Phase 4 (v2.0): Automated ML Engine Manager<br/>(FR-18 — Local Python/REST or ONNX/TFLite plugin, thresholds, batch tagging)"]
    MobileApp["Phase 6 (v3.0): Mobile Field Companion — iOS / Android<br/>(FR-20 — Live field mic recording, auto GPS tagging, offline field queue)"]

    Shell --> Library
    Shell --> Workspace
    Shell --> Species
    Shell --> Settings
    Shell --> Guide

    Library -->|"Open Recording"| Workspace
    Workspace -->|"Click Identified Species Card"| Species
    Workspace -->|"Switch Analysis Engine"| Settings
    ImportModal -->|"File > 512 MB: Audacity Tutorial"| Guide

    Library -->|"Add Audio / Edit Metadata"| ImportModal
    Workspace -->|"Click Highlighted Segment"| VerifyModal
    Library -->|"Export Research Data"| ExportModal
    Workspace -->|"Export Research Data"| ExportModal
    Species -->|"New / Edit Species Profile"| SpeciesEditor
    Species -->|"Import / Export Species Pack"| PackWizard
    VerifyModal -->|"Promote Unknown to New Species"| SpeciesEditor

    Shell -.->|"Online Mode Enabled"| Community
    Settings -.->|"Configure Cloud Sync"| Community
    Settings -.->|"Add ML Adapter"| MLManager
    Workspace -.->|"Run ML Inference"| MLManager
    PackWizard -.->|"Publish / Download Community Packs"| Community
    MobileApp -.->|"Sync Field Recordings"| Community
    MobileApp -.->|"Import Field Queue"| Library

    classDef shell fill:#14532d,stroke:#052e16,stroke-width:2.5px,color:#ffffff
    classDef screen fill:#ecfdf5,stroke:#166534,stroke-width:2px,color:#064e3b
    classDef modal fill:#fffbeb,stroke:#d97706,stroke-width:2px,color:#78350f
    classDef phase3 fill:#faf5ff,stroke:#7e22ce,stroke-width:2px,stroke-dasharray: 7 5,color:#3b0764
    classDef phase4 fill:#eef2ff,stroke:#4338ca,stroke-width:2px,stroke-dasharray: 7 5,color:#1e1b4b
    classDef phase6 fill:#f0fdfa,stroke:#0f766e,stroke-width:2px,stroke-dasharray: 7 5,color:#134e4a

    class Shell shell
    class Library,Workspace,Species,Settings,Guide screen
    class ImportModal,VerifyModal,ExportModal,SpeciesEditor,PackWizard modal
    class Community phase3
    class MLManager phase4
    class MobileApp phase6
```

---

## 4.3 Detailed Screen Specifications (v1.0 Offline Desktop MVP)

### 1. Library & Recordings Dashboard (`library`)
*   **Purpose:** Default landing screen where biologists manage imported field recordings, monitor analysis status, and initiate batch uploads or exports.
*   **Requirements Mapped:** `FR-01`, `FR-02`, `FR-10`, `FR-11`.
*   **Wireframe Reference:** `docs/design/wireframes/01_library_dashboard.excalidraw`.

### 2. Analysis Workspace (`workspace/:recordingId`)
*   **Purpose:** Core BirdNET-inspired review canvas saving researchers from listening to hours of silent audio.
*   **Requirements Mapped:** `FR-03`, `FR-04`, `FR-05`, `FR-06`, `FR-07`, `FR-08`, `FR-09`.
*   **Wireframe Reference:** `docs/design/wireframes/02_analysis_workspace.excalidraw`.

### 3. Species Guide & Detail View (`species_guide` & `species_guide/:speciesId`)
*   **Purpose:** Offline, searchable, and **biologist-editable** field catalog of frog species modeled after BirdNET species cards.
*   **Requirements Mapped:** `FR-06`, `FR-10`, `FR-14`, `FR-15`.
*   **Wireframe Reference:** `docs/design/wireframes/03_species_guide.excalidraw`.

### 4. Settings & Engine Configuration (`settings`)
*   **Purpose:** Manages offline/online mode toggles, swappable audio-matching engine ports, full workspace backups, and local diagnostic logs.
*   **Key UI Components:**
    *   **Connectivity Toggle:** "Offline Mode (Active)" vs. "Online / Community Mode (Coming in v1.5)".
    *   **Audio-Matching Engine Selector:** Switch between `Mock Frog Matcher` and `Local HTTP Adapter` with a "Test Connection" button.
    *   **Data, Storage & Diagnostics Panel:** Displays local `%LOCALAPPDATA%\FroggyCalls\` paths with one-click **"Backup Workspace (`.zip`)"** and **"Open Logs Folder"** buttons.
*   **Requirements Mapped:** `FR-08`, `FR-09`, `FR-10`, `FR-13`, `FR-16`.
*   **Wireframe Reference:** `docs/design/wireframes/04_settings_engine.excalidraw`.

### 5. In-App Biologist User Guide (`help`)
*   **Purpose:** Bundled, jargon-free offline documentation mirroring `docs/user_guide/`—including the **Audacity Audio-Splitting Tutorial** (`01_AUDIO_PREP.md`) and `05_MANAGING_SPECIES_CATALOG.md`—with a button to save `Froggy_Calls_User_Guide.pdf`.
*   **Requirements Mapped:** `FR-12`.
*   **Wireframe Reference:** `docs/design/wireframes/05_in_app_user_guide.excalidraw`.

### Core Modals & Wizards (v1.0)
*   **Modal A — Import & Metadata Dialog:** Validates the **512 MB** file limit (offering a one-click link to the **Audacity Tutorial** in Screen 5 if exceeded) and captures timestamps, GPS, site name, and habitat notes.
*   **Modal B — Segment Verification & Re-Label Modal:** Confirm, reject, re-assign species, annotate `UNKNOWN_FROG` calls, or click **"Promote Unknown to New Species"** (opens Modal D).
*   **Modal C — Data Export Modal (CSV / JSON):** Export verified or all detections for R, Excel, or GIS.
*   **Modal D — Species Profile Editor (`FR-14`):** Form-based builder to manually create, edit, or archive a frog species profile and attach local photos/exemplar audio.
*   **Modal E — Species Pack Import/Export Wizard (`FR-15`):** Export `.frogpack.zip`, download bundled `assets/templates/species_template.csv`, or import `.frogpack.zip` / CSV with deduplication and conflict-resolution preview.