# Changelog

All notable changes to **Froggy Calls** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Planned (Phase 3 — `v1.5.0` Community & Online Collaboration)
*   Toggleable Online / Community Mode sync engine and peer review of `UNKNOWN_FROG` calls.
*   Shared community Species Pack repository and nightly CI integration builds.

---

## [1.1.4] — Documentation Sync
### Changed
*   Updated in-app and downloadable Biologist User Guides (`00_QUICKSTART.md`, `02_REVIEWING_CALLS.md`, `04_FAQ_AND_BACKUPS.md`, `05_MANAGING_SPECIES_CATALOG.md`), `README.md`, and `CHANGELOG.md` to document all `v1.1.0`–`v1.1.3` acoustic workspace, Sample Library, and local audio persistence features.

---

## [1.1.3] — Workspace Control Bar Polish
### Changed
*   Aligned both **Time** and **Freq** zoom sliders vertically on the right side of the Workspace transport bar, placing playback controls top-left and shortcut instructions bottom-left without narrow-window overflow.

---

## [1.1.2] — Spectrogram Y-Axis Drag Panning & Local Audio Persistence
### Added
*   **Y-Axis Spectrogram Drag Panning:** Drag vertically inside a frequency-zoomed spectrogram (or along the left frequency axis) for 1:1 grab-and-drag frequency panning while preserving horizontal x-axis playhead scrubbing.
*   **Persistent Local Library Audio Storage:** Imported recordings are copied into `%LOCALAPPDATA%\FroggyCalls\media\recordings\` via `MediaStore.importLibraryRecordingFile()` so recordings persist even if original external files are moved or deleted, and are included in `.zip` workspace backups. Deleting a recording cleans up its managed copy; legacy entries with missing external files display a **Missing File** warning chip.

---

## [1.1.1] — Independent Frequency Zoom, Sample Library Modal & Library Calls Dropdown
### Added
*   **Independent Frequency Zoom & Pan:** Added vertical spectrogram frequency-slice rendering (`minFreqHz`–`maxFreqHz`) down to a **500 Hz** band with adaptive high-resolution FFT bins (up to 2048), dynamic `kHz`/`Hz` labels, hover-aware mouse-wheel zooming (waveform = Time, spectrogram = Frequency), vertical frequency pan bar, and async recompute sequencing.
*   **Species Guide Sample Library Modal & 3-Sample Card Cap:** Capped frog cards to 3 inline samples and replaced the button with **Sample Library**, listing all samples with multi-file whole-audio upload, play/pause, star/unstar (max 1 featured snippet with brief auto-dismissing warning), and Verify/Re-Label removal confirmation.
*   **Library Expandable Calls Dropdown:** Added collapsible `Calls (N)` dropdowns on Library recording cards with status color coding; clicking a call jumps to it highlighted in the Workspace without auto-playing.
### Changed
*   Updated Workspace right sidebar: clicking a playing sample pauses instead of restarting; clearly highlighted selected rows; standardized status colors (**Confirmed** = green, **Suggested** = yellow, **Unknown** = orange, **Rejected** = red); stacked overlapping spectrogram label tags; replaced the Verify dialog's extra Cancel button with a bottom click-outside note; replaced the **Select Call** icon with a custom horizontally elongated `|----|` range-bracket icon.

---

## [1.1.0] — Post-UAT Acoustic Workspace & Per-Species Audio Library
### Added
*   **Drift Schema v2 (`SpeciesAudioSamples`):** Added multi-clip per-species audio library storage with safe `v1 -> v2` migration, featured playable snippet selection, and automatic sync with `SpeciesProfiles.referenceAudioRelPath`.
*   **Millisecond Spectrogram Zoom & Stepped Slider:** Lowered zoom window floor to **50 ms** with adaptive FFT/stride resolution, millisecond time-axis ticks, and `mm:ss.mmm` playhead clock.
*   **Direct Mouse Scrubbing & Manual Call Selection:** Added YouTube/Kaleidoscope-style click/drag scrubbing, full-width overview/viewport bar, **Spacebar** Play/Pause, **Scrub / Select Call** mode toggle + **Shift+Drag** time-frequency region selection with live ms/Hz readout, and strict 2D detection-box hit-testing.
### Changed
*   Italicized scientific binomials across the Species Guide, Workspace sidebar, Verify Detection dialog, and Species Editor.
*   Updated app icon and top-bar emblem to the frog icon.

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