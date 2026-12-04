# Froggy Calls — Project Roadmap

**Document Version:** 1.3  
**Status:** Updated Baseline (Windows-First Core, Phase 5 macOS/Linux, 512 MB Limit)  
**Target Repository Path:** `docs/developer/02_project_roadmap.md`

---

## 2.1 Strategic Sequencing Rationale

The **Froggy Calls** roadmap is intentionally ordered to maximize delivery speed, long-term legacy sustainability, scientific accuracy, and community utility:

1.  **Legacy & Open-Source Foundation Before Functionality (Phase 1 before Phase 2):** Repository structure, documentation, architectural guardrails, Species Pack specs, and automated QA pipelines are established *first* so any external contributor can immediately clone, understand, and contribute safely before complex feature code exists.
2.  **Windows-First Offline Desktop MVP (Phase 2):** Focuses initial desktop packaging and testing on Windows (with a **512 MB** per-file audio limit + Audacity splitting guide) to expedite `v1.0` delivery while keeping all Flutter code platform-agnostic.
3.  **Community Involvement Before Automation (Phase 3 before Phase 4):** Activating community sharing, collaborative identification of unknown calls, shared Species Pack repositories, and nightly CI builds *prior* to automated ML creates a high-value, peer-verified amphibian bioacoustics dataset.
4.  **Automated ML Integration via API Port (Phase 4):** Connects real machine-learning models directly into the pre-existing `AudioAnalysisPort`, mapping model outputs cleanly to the canonical scientific-name/taxon registry.
5.  **Dedicated macOS & Linux Desktop Expansion (Phase 5):** Once the full desktop feature set (Offline + Community + ML) is mature on Windows, extends native packaging, audio codec verification, and cross-OS CI to macOS and Linux just prior to mobile expansion.
6.  **Dedicated Mobile Expansion (Phase 6):** Isolates mobile-specific hardware concerns (live microphones, battery efficiency, responsive small-screen UX, app store distribution) into the final major phase.

---

## 2.2 Master Phase Overview

| Phase | Target Milestone | Primary Objective | Key Deliverables |
| :--- | :--- | :--- | :--- |
| **Phase 0** | Planning & Design | Lock down scope, architecture, UX flows, and QA standards before initializing code. | SRS (`v1.3`), Project Roadmap, Project Plan, Navigation Diagram, Use Case Doc, QA Plan, Excalidraw wireframes, API Port & Species Pack Specifications. |
| **Phase 1** | **v0.1 Legacy & Open-Source Foundation** | Establish a self-explanatory, clone-and-run repository ready for outside maintainers before core app features exist. | Public Git repo with OSI license, `README.md`, `CONTRIBUTING.md`, `ARCHITECTURE.md`, `API_CONTRACT.md`, `SPECIES_PACK_SPEC.md`, ADRs, `.vscode/extensions.json`, GitHub Actions CI (PR lint/test), starter Flutter desktop scaffold, `sample_data/` (frog audio clips + `sample_species_pack.zip`), and starter Biologist User Guide framework. |
| **Phase 2** | **v1.0 Offline Desktop MVP (Windows-First)** | Deliver a fully functional offline Windows desktop application modeled after BirdNET, powered by the Mock Audio Matcher and a biologist-editable species catalog. | Windows desktop UI, audio import (**512 MB** limit + Audacity splitting guide) & playback, interactive waveform/spectrogram, known/unknown call highlights, local Drift/SQLite DB + managed `media/` store, **In-App Species Profile Builder**, **Promote-from-Unknown** flow, **`.frogpack.zip` / CSV Species Pack Import & Export**, full `.zip` Workspace Backup, CSV/JSON detection export, Windows installer, and complete Biologist User Guide (Markdown + PDF). |
| **Phase 3** | **v1.5 Community & Online Collaboration** | Activate toggleable online mode so researchers and citizen scientists can share recordings, identify unknown calls, and curate regional Species Packs. | Toggleable Offline/Online sync engine, backend API & cloud database, community review queue for unknown frog calls, **community-curated Species Pack repository** with taxonomic conflict resolution & pack versioning, curated training-dataset export tools, and **nightly CI/integration builds** activated for live cloud stability. |
| **Phase 4** | **v2.0 Automated ML Engine Integration** | Plug real amphibian bioacoustics ML models—informed and benchmarked by Phase 3 community labels—into `AudioAnalysisPort`. | Local Python/REST or ONNX/TFLite engine adapter mapped to canonical taxon IDs, engine selector in Settings, confidence threshold controls, automated batch tagging, and precision/recall benchmarks. |
| **Phase 5** | **v2.5 Cross-Platform Desktop (macOS & Linux)** | Expand the mature Windows desktop application (Offline + Community + ML) to macOS and Linux with native packaging and full feature parity. | Native macOS (`.dmg` / `.app`) and Linux (`.AppImage` / `.deb`) builds, OS-specific audio playback and ML sidecar verification, expanded GitHub Actions CI matrix (Windows/macOS/Linux), and updated OS install instructions in `00_QUICKSTART.md`. |
| **Phase 6** | **v3.0 Mobile Platform Expansion** | Extend the shared Flutter codebase to mobile devices so biologists can capture, tag, and review frog calls directly in the field. | Responsive iOS and Android UI layouts, live field microphone recording with automatic GPS metadata, offline field-queue sync to desktop/cloud, and Apple App Store / Google Play releases. |

---

## 2.3 Phase Exit Criteria & Quality Gates

A phase is not considered complete until both its **functional deliverables** and its **QA exit gates** pass:

*   **Phase 0 Exit Gate:** All core planning documents (`01` through `06`), `SPECIES_PACK_SPEC.md`, and initial Excalidraw screen wireframes are reviewed and approved.
*   **Phase 1 (`v0.1`) Exit Gate:** A brand-new developer can clone the repo, install recommended VS Code extensions, and pass `flutter analyze` and starter `flutter test` suites locally and in GitHub Actions PR CI without undocumented steps.
*   **Phase 2 (`v1.0`) Exit Gate:** Minimum 80% unit test coverage across data, audio, and Species Pack layers; passing Windows desktop E2E integration tests (including 512 MB file-limit warning, manual species creation, `.frogpack.zip` import/conflict resolution, and workspace backup); verified 60 FPS stability on 512 MB (~95-minute mono WAV) stress tests; successful completion of **Biologist UAT #1** on Windows.
*   **Phase 3 (`v1.5`) Exit Gate:** Passing automated sync-conflict resolution, taxonomic deduplication, and intermittent-network recovery tests; nightly CI pipeline active and green; successful completion of **Biologist UAT #2** (collaborative tagging and shared Species Pack curation).
*   **Phase 4 (`v2.0`) Exit Gate:** Automated ML benchmark suite meets agreed precision, recall, and inference-latency thresholds against Phase 3 community-verified recordings without breaking the `v1.0` API contract.
*   **Phase 5 (`v2.5`) Exit Gate:** Passing native build, audio/spectrogram, cloud sync, and ML adapter E2E tests on macOS and Linux; verified `.dmg` and Linux package installs.
*   **Phase 6 (`v3.0`) Exit Gate:** Passing responsive mobile golden tests, background-recording/battery-drain tests, and physical iOS/Android field trials in zero-connectivity environments.