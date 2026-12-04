# Froggy Calls — Project Plan

**Document Version:** 1.5  
**Status:** Updated Baseline (Windows-First Core, Phase 5 macOS/Linux, 512 MB Limit, Full Repo & Runtime Hygiene)  
**Target Repository Path:** `docs/developer/03_project_plan.md`

---

## 3.1 Software, Tools & Dependencies

Every tool and dependency is selected for cross-platform reliability, open-source longevity, and low onboarding friction for future contributors.

### IDE & Code Editor
*   **Visual Studio Code (VS Code)** — Preferred lightweight, cross-platform IDE with first-class Dart/Flutter support and shareable workspace settings (`.vscode/extensions.json`) so incoming contributors can install the exact required plugin set in one click.
    *   **Dart & Flutter (Official Extensions):** Mandatory core extensions providing syntax highlighting, Hot Reload/Hot Restart, Widget Inspector, Flutter DevTools integration, and SDK commands.
    *   **Error Lens:** Surfaces compiler errors, null-safety issues, and linter warnings inline next to code, maintaining strict code quality across open-source contributions.
    *   **Pubspec Assist:** Searches and adds `pub.dev` dependencies directly to `pubspec.yaml` without manual version lookups.
    *   **GitLens:** Exposes inline commit history and blame annotations so future maintainers can understand *why* past engineering decisions were made.
    *   **Markdown Preview Mermaid Support:** Renders plain-text Mermaid navigation and architecture diagrams directly inside VS Code when editing `/docs`.
    *   **Excalidraw Editor:** Opens and edits Git-tracked `.excalidraw` wireframe files directly inside the IDE.
    *   **SQLite Viewer:** Allows developers to inspect local `.sqlite` database tables during offline debugging without switching tools.

### Application Framework & Core Packages
*   **Flutter (with Dart SDK)** — Scalable, single-codebase UI framework targeting Windows first in Phases 2–4 (`v1.0`–`v2.0`), expanding to macOS and Linux in Phase 5 (`v2.5`), and sharing core domain/data code with iOS and Android in Phase 6 (`v3.0`).
    *   **`flutter_riverpod`:** Compile-safe state management and dependency injection (using modern `Notifier` / `AsyncNotifier` patterns) that cleanly decouples UI widgets from swappable adapters—essential for toggling between the Mock Engine, Cloud Sync, and future ML models.
    *   **`drift` & `drift_flutter` (dev dependencies: `drift_dev`, `build_runner`):** Reactive, type-safe SQLite persistence layer providing compile-time SQL checks, schema migration tooling, and background isolate threading so database I/O never interrupts audio playback.
        *   *Code Generation Policy:* Generated `*.g.dart` files are **excluded from Git** (via `.gitignore`) and regenerated deterministically via `dart run build_runner build --delete-conflicting-outputs` locally and in GitHub Actions CI before running `flutter analyze` and `flutter test`.
    *   **`archive`:** Pure Dart ZIP/tar compression and extraction library powering standardized **`.frogpack.zip`** Species Pack import/export and one-click **Full Workspace (`.zip`) Backups** (SQLite + `media/`).
    *   **`media_kit` & `media_kit_libs_audio` (alternative: `audioplayers`):** Cross-platform native audio playback offering robust codec support (WAV, FLAC, MP3, OGG) and reliable seek/playback streams across desktop operating systems.
    *   **`fftea`:** Pure Dart Fast Fourier Transform (FFT) and Short-Time Fourier Transform (STFT) library with windowing functions for computing spectrograms in background Dart Isolates without complex native C++ bindings.
    *   **`desktop_drop` & `file_picker`:** Native OS file dialogs and drag-and-drop ingestion for audio files, reference photos, and `.frogpack.zip` / CSV imports.
    *   **`dio`:** Full-featured HTTP client with interceptors, timeouts, and multipart uploads; supports the local HTTP analysis port stub (Phase 2), community cloud sync (Phase 3), and local ML sidecar servers (Phase 4).
    *   **`uuid`:** Generates client-side UUIDv4 primary keys so offline records and custom species merge cleanly into the Phase 3 cloud database without ID collisions.
    *   **`csv`:** Exports verified detections and handles `species.csv` template import/export for Excel, R, Python, and GIS workflows.
    *   **`flutter_lints` (or `very_good_analysis`):** Enforces uniform Dart style and strict static analysis rules on every Pull Request.
    *   **`drift_studio` (Debug-only optional package):** In-app SQLite inspector for verifying local database state during development.

### Runtime Storage & Local Diagnostics (Windows v1.0)
All runtime user data is stored outside the install directory under `%LOCALAPPDATA%\FroggyCalls\` (resolved via `path_provider` so macOS and Linux automatically use standard OS app-data directories in Phase 5):
*   `%LOCALAPPDATA%\FroggyCalls\froggy_calls.sqlite` — Primary Drift SQLite database.
*   `%LOCALAPPDATA%\FroggyCalls\media\` — App-managed frog photos and exemplar call audio referenced by relative paths.
*   `%LOCALAPPDATA%\FroggyCalls\logs\` — Lightweight rotating plain-text error logs (accessible in one click via **Settings -> Open Logs Folder** for attaching to GitHub Bug Reports).

### Dual Licensing Policy (Code vs. Bioacoustic Data)
*   **Application Source Code:** Licensed under an OSI-approved open-source license in root **`LICENSE`**.
*   **Sample Audio & Community Species Packs:** All committed frog recordings in `sample_data/` are documented in **`sample_data/ATTRIBUTION.md`** under open scientific data licenses (**CC0** or **CC-BY 4.0**) so researchers can redistribute and benchmark freely without legal ambiguity.

---

## 3.2 Work Breakdown Structure (Phases 0, 1, and 2)

| Phase | Workstream | Task Breakdown | Primary Deliverable | Dependencies |
| :--- | :--- | :--- | :--- | :--- |
| **Phase 0** | **1. Planning & UX Design** | Finalize SRS (`v1.4`), Roadmap, and Project Plan (`v1.5`); draft Navigation Diagram, Use Case Doc, QA Strategy, `API_CONTRACT.md`, and `SPECIES_PACK_SPEC.md`; sketch main desktop screens in Excalidraw. | Complete `/docs/developer/` planning bundle & `/docs/design/` visual assets. | None |
| **Phase 1 (v0.1)** | **2. Legacy Repo & CI Foundation** | Initialize public GitHub repo with `LICENSE`, `CODE_OF_CONDUCT.md`, `CHANGELOG.md`, `.gitignore`, and `.gitattributes`; configure `.vscode/extensions.json`, `flutter_lints`, YAML GitHub Issue Forms, `PULL_REQUEST_TEMPLATE.md`, and GitHub Actions PR CI (Windows runner); write `README.md`, `CONTRIBUTING.md`, `docs/SUBMISSIONS.md`, `ARCHITECTURE.md`, `API_CONTRACT.md`, and `SPECIES_PACK_SPEC.md`; bundle `assets/templates/species_template.csv` and `sample_data/ATTRIBUTION.md`; commit passing Flutter desktop shell. | Clone-and-run legacy-ready `v0.1` repository with green CI gates and structured issue forms. | Workstream 1 |
| **Phase 2 (v1.0)** | **3. Data, Media & Species Pack Layer** | Define domain models (`Recording`, `DetectionSegment`, `Species` with provenance/taxon keys/archive flag, `AnalysisConfig`); build Drift SQLite schema with UUIDv4 keys and `sync_status` columns; implement managed local `media/` store and rotating `logs/`; build `.frogpack.zip` & `species.csv` parser/exporter with taxonomic deduplication and conflict resolution; write in-memory DB & pack unit tests. | Tested local database, managed media store, and Species Pack engine. | Workstream 2 |
| **Phase 2 (v1.0)** | **4. API Port & Mock Engine** | Implement abstract `AudioAnalysisPort` interface mapping detections via canonical `scientific_name` / `gbif_taxon_key`; build `MockAudioAnalysisAdapter`; implement `HttpAudioAnalysisAdapter` stub using `dio`; write `mocktail` contract & error-handling tests. | Swappable analysis layer with passing contract tests. | Workstream 3 |
| **Phase 2 (v1.0)** | **5. Audio Engine & Visualizer** | Build drag-and-drop/file-picker ingestion enforcing the **512 MB file limit** (with Audacity tutorial link on oversize files); integrate `media_kit` playback; implement Isolate-based chunked PCM decoding and `fftea` spectrogram/waveform renderer with color-coded known/unknown highlight overlays and golden visual tests. | Responsive 60 FPS interactive audio review canvas. | Workstream 2, 4 |
| **Phase 2 (v1.0)** | **6. BirdNET-Style Desktop UI & Species Builder** | Build Library Dashboard, Analysis Workspace (with Promote-from-Unknown shortcut), Species Guide, **Species Profile Editor Modal**, **Species Pack Import/Export Wizard**, Settings (with Offline/Online toggle, Full `.zip` Workspace Backup, & Open Logs Folder), CSV/JSON detection export, and In-App Help viewer. | Complete interactive Windows `v1.0` desktop application. | Workstream 3, 4, 5 |
| **Phase 2 (v1.0)** | **7. Windows QA, Biologist UAT & Release** | Run Windows `integration_test` E2E flows and 512 MB WAV stress benchmarks; finalize jargon-free Biologist User Guide (including Audacity splitting tutorial & `05_MANAGING_SPECIES_CATALOG.md` + automated PDF); conduct **Biologist UAT #1** (logging feedback into GitHub Issues/Discussions); package Windows installer and tag `v1.0.0`. | Verified, legacy-documented `v1.0.0` Windows release. | Workstream 6 |

---

## 3.3 Legacy Repository Blueprint & Biologist User Guide

```text
froggy_calls/
├── .github/
│   ├── workflows/
│   │   └── ci.yml                       # PR build_runner, lint, format, unit/widget tests, PDF User Guide
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.yml               # Guided YAML form for bugs (OS, audio format/size, logs, steps)
│   │   ├── feature_request.yml          # Guided YAML form for bioacoustics workflow ideas
│   │   ├── species_pack_issue.yml       # Guided YAML form for .frogpack.zip / CSV catalog issues
│   │   └── config.yml                   # Issue chooser menu (disables blank issues, links Discussions)
│   └── PULL_REQUEST_TEMPLATE.md         # Contributor PR Definition-of-Done checklist
├── .vscode/
│   └── extensions.json                  # Auto-recommends required VS Code extensions on open
├── assets/
│   └── templates/
│       └── species_template.csv         # Bundled & downloadable blank CSV template for Excel/R
├── docs/
│   ├── SUBMISSIONS.md                   # Plain-language guide for submitting bugs, ideas, UAT, & PRs
│   ├── design/                          # VISUAL DESIGN ARTIFACTS
│   │   ├── froggy_calls_navigation_preview.html
│   │   └── wireframes/                  # Version-controlled .excalidraw screen sketches
│   ├── user_guide/                      # NON-TECHNICAL DOCUMENTATION FOR BIOLOGIST RESEARCHERS
│   │   ├── 00_QUICKSTART.md             # Plain-language install (no Git/coding) & first import
│   │   ├── 01_AUDIO_PREP.md             # Supported formats, 512 MB limit, & Audacity splitting tutorial
│   │   ├── 02_REVIEWING_CALLS.md        # Reading spectrograms, known/unknown highlights, tagging
│   │   ├── 03_EXPORTING_DATA.md         # Exporting CSV/JSON for Excel, R, Python, & GIS
│   │   ├── 04_FAQ_AND_BACKUPS.md        # Full .zip workspace backups, logs, troubleshooting
│   │   └── 05_MANAGING_SPECIES_CATALOG.md # Creating frog profiles, promoting unknowns, .frogpack.zip/CSV
│   └── developer/                       # TECHNICAL DOCUMENTATION FOR SOFTWARE CONTRIBUTORS
│       ├── 01_requirements.md
│       ├── 02_project_roadmap.md
│       ├── 03_project_plan.md
│       ├── 04_navigation_diagram.md
│       ├── 05_use_cases.md
│       ├── 06_qa_and_testing.md         # Test pyramid, PR Definition of Done, UAT checklists
│       ├── API_CONTRACT.md              # Exact schema & Dart interface for future ML/cloud ports
│       ├── SPECIES_PACK_SPEC.md         # Standardized .frogpack.zip & CSV import/export spec
│       ├── ARCHITECTURE.md              # Layer diagram, Drift DB schema, managed media/sync guide
│       └── adr/                         # Architecture Decision Records
├── integration_test/                    # Desktop E2E workflow tests
├── lib/
│   ├── core/                            # Theme, constants, rotating logger, feature flags
│   ├── data/
│   │   ├── local_db/                    # Drift SQLite tables, migrations, & DAOs (*.g.dart ignored)
│   │   ├── media_store/                 # Managed local photo & reference-audio file manager
│   │   ├── species_pack/                # .frogpack.zip & CSV validator, importer, exporter
│   │   ├── repositories/                # Abstract repositories (ready for Phase 3 cloud sync)
│   │   └── audio_engine/
│   │       ├── analysis_port.dart
│   │       ├── mock_analysis_adapter.dart
│   │       └── http_analysis_adapter.dart
│   ├── features/
│   │   ├── library/                     # Imported recordings dashboard & batch upload
│   │   ├── workspace/                   # Waveform, spectrogram, & known/unknown call highlights
│   │   ├── species_guide/               # Frog cards, Species Profile Editor, Pack Import/Export Wizard
│   │   └── settings/                    # Engine config, workspace .zip backup, Open Logs Folder, Help
│   └── main.dart
├── sample_data/                         # Royalty-free frog clips, silent/malformed clips, sample_species_pack.zip
│   └── ATTRIBUTION.md                   # CC0 / CC-BY 4.0 provenance & licensing for sample recordings
├── test/
│   ├── unit/                            # Domain, Drift DB, FFT math, Species Pack, & API port tests
│   ├── widget/                          # UI component & Riverpod state tests
│   └── golden/                          # Spectrogram/waveform visual regression snapshots
├── .gitattributes                       # Enforces consistent LF line endings across Windows/macOS/Linux
├── .gitignore                           # Blocks stray .wav/.sqlite/media dumps & generated *.g.dart
├── CHANGELOG.md                         # Release history (v0.1 through v3.0)
├── CODE_OF_CONDUCT.md                   # Community standards for biologists & developers
├── CONTRIBUTING.md
├── LICENSE
└── README.md
```