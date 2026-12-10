# 🐸 Froggy Calls

**Open-source, offline-first amphibian bioacoustics analysis for field biologists.**

Froggy Calls is a cross-platform desktop application built with Flutter, modeled after BirdNET's clean visual workflow and tailored specifically for frog and toad vocalizations. Import raw field audio, inspect interactive waveforms and spectrograms, jump directly to highlighted **Known** and **Unknown** frog calls, build or share regional **Species Packs**, and export clean research datasets for Excel, R, Python, or GIS—all without an internet connection.

---

## 🎯 Who Is This For?

*   **Biologist Researchers & Field Ecologists:** Spend less time listening to hours of silent wetland recordings. No coding, Git, or command-line experience is required to use the desktop app or report issues.
*   **Open-Source Developers & Bioacoustics Engineers:** A clean, legacy-ready Flutter codebase with a decoupled `AudioAnalysisPort` for plugging in custom or ML-powered frog-call matchers.

---

## ✨ Key Features (v1.1 Windows Desktop)

*   **Persistent Offline Audio Library (Up to 512 MB per file):** Drag-and-drop `WAV`, `MP3`, `FLAC`, or `OGG` recordings with automatic header/GPS inspection, managed local audio persistence under `media/recordings/` (so moving or deleting original files won't break your library), expandable color-coded **Calls** dropdowns on each recording card, and an offline **Audacity splitting tutorial** for larger multi-hour files.
*   **Interactive Waveform & Millisecond/Frequency-Zoom Spectrogram:** Smooth, 60 FPS background-computed visualization with direct mouse scrubbing, full-width overview/viewport bar, independent **Time** (down to `50 ms`) and **Freq** (down to `500 Hz`) zoom sliders, y-axis drag panning on zoomed spectrograms, hover-aware scroll-wheel zoom, **Select Call (`|----|`) / Shift+Drag** manual call labeling, strict 2D box hit-testing, and status color coding (**Green = Confirmed**, **Yellow = Suggested**, **Orange = Unknown**, **Red = Rejected**).
*   **BirdNET-Style Editable Species Catalog & Per-Species Sample Libraries:**
    *   Browse frog profiles with italicized scientific names, reference photos, frequency bands, habitat notes, and a **Play Featured Snippet** button.
    *   **Per-Species Sample Library:** Preview up to 3 samples on each frog card and open **Sample Library** to manage all clipped calls and multi-file audio uploads, star/unstar a featured snippet, or remove samples with confirmation.
    *   **Manual Species Builder:** Create, edit, or archive frog profiles directly in-app, or **Promote an Unknown Call** straight into a new species entry.
    *   **Standardized Species Packs (`.frogpack.zip` & CSV):** Bulk-import or share regional catalogs using Excel/R-friendly CSV templates (`assets/templates/species_template.csv`) or self-contained `.frogpack.zip` archives.
*   **100% Offline-First & Archival:** Stores structured data in an open **SQLite** database alongside a managed `media/` folder and rotating `logs/` under `%LOCALAPPDATA%\FroggyCalls\`, with one-click **Full Workspace (`.zip`) Backups** and **CSV/JSON** exports.
*   **Pluggable Audio-Matching Engine:** Ships with a deterministic offline **Mock Engine** and a documented `AudioAnalysisPort` (`API_CONTRACT.md`) ready for local HTTP/REST or ML models.

---

## 🗺️ Project Roadmap

| Phase | Milestone | Focus |
| :--- | :--- | :--- |
| **Phase 1** | `v0.1` — Foundation *(Completed)* | Public repo governance, architecture & spec docs, structured GitHub Issue/PR templates, CI/QA gates, sample data, starter Flutter shell. |
| **Phase 2** | `v1.0` — Offline Desktop MVP *(Current)* | **Windows-first** offline desktop app, spectrogram review, Species Profile Builder, `.frogpack.zip`/CSV, Mock Engine. |
| **Phase 3** | `v1.5` — Community & Online | Toggleable Online Mode, cloud sync, peer verification of `UNKNOWN_FROG` calls, shared Species Pack repository. |
| **Phase 4** | `v2.0` — Automated ML | Plugging real amphibian ML models (Python/REST, ONNX, TFLite) into `AudioAnalysisPort`. |
| **Phase 5** | `v2.5` — macOS & Linux | Native macOS (`.dmg`) and Linux (`.AppImage`/`.deb`) desktop builds with full feature parity. |
| **Phase 6** | `v3.0` — Mobile Field App | iOS & Android companion for live wetland recording, auto-GPS tagging, and offline field queuing. |

---

## 🌿 For Biologist Researchers (No Coding Required)

If you are here to analyze frog recordings, you do **not** need to install Flutter or Git:
1.  Download the latest Windows installer from the **GitHub Releases** page *(available starting at `v1.0.0`)*.
2.  Read our plain-language guides in **`docs/user_guide/`**:
    *   `00_QUICKSTART.md` — Installing the app and running your first recording
    *   `01_AUDIO_PREP.md` — Supported formats, the 512 MB limit, and splitting large files in Audacity
    *   `02_REVIEWING_CALLS.md` — Reading spectrograms and verifying Known vs. Unknown calls
    *   `03_EXPORTING_DATA.md` — Exporting CSV/JSON for Excel, R, Python, and GIS
    *   `04_FAQ_AND_BACKUPS.md` — One-click `.zip` workspace backups, logs, and troubleshooting
    *   `05_MANAGING_SPECIES_CATALOG.md` — Creating frog profiles and importing/exporting `.frogpack.zip` or CSV files
3.  Found a bug or have a workflow idea? Read **`docs/SUBMISSIONS.md`** to submit via our simple browser forms—no Git or Markdown needed!

---

## 🛠️ For Software Contributors (Quickstart)

### Prerequisites (Windows v1.0 Target)
*   **Flutter SDK** (stable channel) with Windows desktop support enabled (`flutter config --enable-windows-desktop`)
*   **Visual Studio 2022** with the *Desktop development with C++* workload
*   **Visual Studio Code** (recommended — opening this repo prompts you to install `.vscode/extensions.json`)

### Clone & Run
```bash
git clone https://github.com/Thorseph/froggy_calls.git
cd froggy_calls

# Fetch dependencies and generate Drift SQLite code (*.g.dart is gitignored)
flutter pub get
dart run build_runner build --delete-conflicting-outputs

# Verify static analysis and tests pass
flutter analyze
flutter test

# Launch the Windows desktop app
flutter run -d windows
```

### Documentation Map

> **Planning Documents:** All project planning, architecture, and design documents are located in [`docs/developer/`](docs/developer/) and [`docs/design/`](docs/design/).

*   **[`docs/SUBMISSIONS.md`](docs/SUBMISSIONS.md)** — How to report bugs, suggest features, submit UAT feedback, or open PRs
*   **[`docs/design/`](docs/design/)** — Planning & UI navigation design files:
    *   [`docs/design/froggy_calls_navigation_preview.html`](docs/design/froggy_calls_navigation_preview.html) — Interactive navigation diagram preview
*   **[`docs/developer/`](docs/developer/)** — Core planning documents & technical specifications:
    *   [`docs/developer/01_requirements.md`](docs/developer/01_requirements.md) — Software Requirements Specification (SRS)
    *   [`docs/developer/02_project_roadmap.md`](docs/developer/02_project_roadmap.md) — Project Roadmap
    *   [`docs/developer/03_project_plan.md`](docs/developer/03_project_plan.md) — Project Plan
    *   [`docs/developer/04_navigation_diagram.md`](docs/developer/04_navigation_diagram.md) — Navigation Diagram
    *   [`docs/developer/05_use_cases.md`](docs/developer/05_use_cases.md) — Use Cases
    *   [`docs/developer/06_qa_and_testing.md`](docs/developer/06_qa_and_testing.md) — QA & Testing Plan
    *   [`docs/developer/API_CONTRACT.md`](docs/developer/API_CONTRACT.md) — Audio Matching API Contract
    *   [`docs/developer/SPECIES_PACK_SPEC.md`](docs/developer/SPECIES_PACK_SPEC.md) — Species Pack Specification
*   **[`CHANGELOG.md`](CHANGELOG.md)** & **[`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)** — Release history and community standards

---

## 🤝 Contributing & Licensing

We welcome contributions from software engineers, bioacoustics researchers, and citizen scientists alike! Please read **`CONTRIBUTING.md`** and **`CODE_OF_CONDUCT.md`** before participating.

*   **Source Code:** Licensed under the OSI-approved open-source license in **`LICENSE`**.
*   **Sample Bioacoustic Data (`sample_data/`):** Licensed under **CC0** / **CC-BY 4.0** as documented in **`sample_data/ATTRIBUTION.md`**.