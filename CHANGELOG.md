# Changelog

All notable changes to **Froggy Calls** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Planned (Phase 2 — `v1.0.0` Windows-First Offline Desktop MVP)
*   Windows desktop audio ingestion (up to 512 MB per file) with Audacity splitting tutorial for larger recordings.
*   Interactive 60 FPS Waveform & Spectrogram workspace with Known/Unknown call highlights.
*   BirdNET-style Species Guide, In-App Species Profile Editor (Modal D), Promote-from-Unknown shortcut, and `.frogpack.zip` / CSV Species Pack Wizard (Modal E).
*   Drift/SQLite local persistence, managed `media/` store, rotating `logs/`, and one-click `.zip` Workspace Backup.
*   Decoupled `AudioAnalysisPort` shipping with `MockAudioAnalysisAdapter`.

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