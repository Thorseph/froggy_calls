# Changelog

All notable changes to **Froggy Calls** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Planned (Phase 3 — `v1.5.0` Community & Online Collaboration)
*   Toggleable Online / Community Mode sync engine and peer review of `UNKNOWN_FROG` calls.
*   Shared community Species Pack repository and nightly CI integration builds.

---

## [1.0.0] — Phase 2: Offline Desktop MVP (Windows-First)

### Added
*   **Data, Media & Species Pack Engine (Workstream 3):**
    *   Drift/SQLite schema (`SpeciesProfiles`, `AudioRecordings`, `Detections`, `SpeciesPackImports`, `AppSettings`) with UUIDv4 primary keys, `sync_status`, foreign-key safe retirement (`archiveSpecies()`), and `Promote-from-Unknown` atomic transactions.
    *   `MediaStore` managing local photos/exemplar audio under `%LOCALAPPDATA%\FroggyCalls\media\` with path-traversal protection and one-click `.zip` Workspace Backup.
    *   `SpeciesPackService` parsing, previewing, importing (with `skipExisting`, `updateEmptyOnly`, `overwrite` strategies), and exporting `.frogpack.zip` and `species_template.csv` off the main thread.
    *   Rotating plain-text `AppLogger` under `%LOCALAPPDATA%\FroggyCalls\logs\`.
*   **Audio-Matching API Port & Mock Engine (Workstream 4):**
    *   `AudioAnalysisPort` interface (`API_CONTRACT.md` v1.0), deterministic `MockAudioAnalysisAdapter` (with `.mock.json` sidecar & silence support), `HttpAudioAnalysisAdapter` (`dio` 1-to-1 HTTP status mapping), and `AnalysisOrchestrator`.
*   **Audio Engine & Interactive Visualizer (Workstream 5):**
    *   `AudioFileInspector` enforcing the **512 MB** v1.0 per-file limit and header parsing across WAV, FLAC, MP3, and OGG.
    *   Isolate-based chunked WAV `SpectrogramEngine` (`fftea` STFT + waveform envelope + WAV segment clipping) and `AudioPlaybackNotifier` (`media_kit`).
    *   60 FPS `AudioTimelineCanvas` rendering synchronized Waveform + Spectrogram with Known (Green) and Unknown (Amber) call highlights.
*   **Desktop UI & Modals A–E (Workstream 6):**
    *   All 5 persistent Navigation Rail screens (`Library`, `Analysis Workspace`, `Species Guide`, `Settings`, `In-App Biologist User Guide`) wired to Riverpod state.
    *   **Modal A** (Import & Metadata + Audacity link), **Modal B** (Verify/Re-Label + Promote-from-Unknown), **Modal C** (CSV/JSON Export with GPS redaction), **Modal D** (Species Profile Editor), and **Modal E** (Species Pack Import/Export Wizard).
*   **Biologist User Guides & QA Suite (Workstream 7):**
    *   Offline `docs/user_guide/` series (`00_QUICKSTART.md`–`05_MANAGING_SPECIES_CATALOG.md`, including the Audacity >512 MB splitting tutorial).
    *   Synthetic `CC0 1.0` `sample_data/` fixtures, `tool/generate_stress_wav.dart`, and `integration_test/app_e2e_test.dart`.

---

## [0.1.0] — Phase 1: Legacy & Open-Source Foundation

### Added
*   **Starter Flutter Desktop Shell:**
    *   `pubspec.yaml` and strict `analysis_options.yaml` (`flutter_lints`).
    *   `lib/main.dart` implementing the Windows-first Material 3 persistent Navigation Rail (`Library`, `Analysis Workspace`, `Species Guide`, `Settings & Engine`, `Biologist User Guide`) and top status bar (`Mock Engine v0.1` / `Offline Mode`).
    *   `test/widget_test.dart` verifying shell launch, status indicators, and rail navigation for green CI.
*   **Planning & Technical Specifications (`docs/developer/`):**
    *   Software Requirements Specification (`01_requirements.md`), Project Roadmap (`02_project_roadmap.md`), Project Plan (`03_project_plan.md`), Navigation Diagram (`04_navigation_diagram.md`), Use Cases (`05_use_cases.md`), and QA & Testing Plan (`06_qa_and_testing.md`).
    *   Audio-Matching API Port Contract (`API_CONTRACT.md` v1.1) and Species Pack Specification (`SPECIES_PACK_SPEC.md`).
*   **Visual Design (`docs/design/`):** Interactive HTML navigation diagram preview (`froggy_calls_navigation_preview.html`).
*   **Repository Governance & Contributor Tooling:**
    *   `README.md`, `CONTRIBUTING.md`, `docs/SUBMISSIONS.md`, `CODE_OF_CONDUCT.md`, `.gitignore`, and `.gitattributes`.
    *   Structured YAML GitHub Issue Forms (`bug_report.yml`, `feature_request.yml`, `species_pack_issue.yml`, `config.yml`) and `PULL_REQUEST_TEMPLATE.md`.
    *   Windows-first GitHub Actions PR CI workflow (`.github/workflows/ci.yml`) and `.vscode/extensions.json`.
*   **Species Pack Starter Template:** Bundled `assets/templates/species_template.csv` for Excel and R users.