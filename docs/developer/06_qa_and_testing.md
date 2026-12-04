# Froggy Calls — Quality Assurance & Testing Plan

**Document Version:** 1.2  
**Status:** Updated Baseline (Windows-First Core, 512 MB File Limit, Phase 5 macOS/Linux)  
**Target Repository Path:** `docs/developer/06_qa_and_testing.md`

---

## 6.1 QA Philosophy & Objectives

Because **Froggy Calls** is both a scientific research tool for field biologists and a legacy open-source software project, Quality Assurance (QA) is treated as a foundational engineering discipline rather than an afterthought.

Our QA strategy serves three core goals:
1.  **Scientific Data Integrity:** Ensure audio timestamps, frequency bounds, taxonomic mappings (`scientific_name` / GBIF IDs), user verifications, and exported CSV/JSON datasets are 100% accurate and never silently corrupted.
2.  **Legacy Contributor Safety:** Provide fast, automated test suites and CI gates so future developers can refactor code, upgrade Flutter, or plug in new ML engines with immediate confidence that existing workflows remain unbroken.
3.  **Biologist Usability:** Validate every major release with non-engineer researchers using real field recordings and the offline `docs/user_guide/`.

---

## 6.2 Testing Pyramid & Coverage Targets

| Test Layer | Tooling | Scope & Focus | Coverage / Target | Execution Cadence |
| :--- | :--- | :--- | :--- | :--- |
| **1. Static Analysis** | `dart format`, `flutter analyze` (`flutter_lints` / `very_good_analysis`) | Formatting uniformity, null-safety, unused code, and lint rules. | 0 errors, 0 warnings | Every commit & Pull Request (CI Gate) |
| **2. Unit Tests** | `flutter_test`, `mocktail`, in-memory Drift SQLite | Domain models, Drift DAOs & migrations, **512 MB** file-limit enforcement, UUID/sync columns, FFT spectrogram math, `AudioAnalysisPort` JSON parsing/error handling, `.frogpack.zip` & `species.csv` validation/deduplication, CSV/JSON export. | **At least 80%** line coverage on `lib/data/` and `lib/core/` | Every Pull Request (CI Gate) |
| **3. Widget & Golden Tests** | `flutter_test`, `matchesGoldenFile` (or `alchemist`) | UI state transitions, Species Profile Editor form validation, Species Pack Import Conflict Preview, Offline/Online toggle scaffold, and pixel-accurate spectrogram highlight overlays. | All primary screens & modals covered | Every Pull Request (CI Gate) |
| **4. Integration (E2E) Tests** | `integration_test` + `sample_data/` | End-to-end desktop flows: import WAV -> run Mock Engine -> verify/promote Unknown call -> import `.frogpack.zip` -> backup workspace `.zip` -> export CSV. | Core v1.0 happy paths & key exception paths | Pre-merge to `main` & release tags (Windows in Phases 2–4; **nightly builds begin in Phase 3**; + macOS/Linux in Phase 5) |
| **5. Stress & Edge-Case Tests** | Automated benchmark scripts | **512 MB** (~95-minute mono WAV) memory/FPS stability, oversized (>512 MB) file rejection, corrupted audio handling, malformed `.frogpack.zip` archives, zero-detection silence. | Pass all SLA thresholds (see Section 6.6) | Prior to every minor/major release tag |
| **6. User Acceptance Testing (UAT)** | Biologist UAT Script & Checklist (Section 6.7) | Real-world field recorder files, Audacity splitting tutorial clarity, spectrogram legibility, custom species building, R/Excel CSV compatibility, and clarity of `docs/user_guide/`. | 100% Critical UAT checks passed | Prior to `v1.0`, `v1.5`, `v2.0`, and `v3.0` |

---

## 6.3 `sample_data/` Test Fixture Specification

To ensure deterministic, offline-capable testing for all contributors and CI runners, Phase 1 (`v0.1`) commits a lightweight, royalty-free `sample_data/` bundle directly into the repository:

```text
sample_data/
├── audio/
│   ├── valid_gray_treefrog_15s.wav          # Clean 44.1 kHz mono WAV with clear trills (1.8–2.6 kHz)
│   ├── valid_chorus_mixed_30s.flac          # Multi-species clip (tests FLAC decoding & overlapping calls)
│   ├── edge_silence_10s.wav                 # Pure silence (tests zero-detection banner, UC-02 A1)
│   ├── edge_corrupted_header.wav            # Truncated/invalid WAV header (tests graceful skip, UC-01 A1)
│   └── edge_unsupported.txt                 # Renamed/invalid file type (tests format rejection)
├── mock_responses/
│   ├── valid_gray_treefrog_response.json    # Deterministic v1.0 API contract payload (KNOWN + UNKNOWN_FROG)
│   └── malformed_engine_response.json       # Missing required fields (tests API contract error handling)
├── species_packs/
│   ├── sample_species_pack.frogpack.zip     # Valid 5-species pack with manifest.json, species.json, & media/
│   ├── sample_species_template.csv          # Valid CSV matching Excel/R biologist workflow
│   ├── conflict_species_pack.frogpack.zip   # Contains duplicate scientific_name to test Skip/Update/Overwrite
│   └── malformed_missing_media.frogpack.zip # References a nonexistent photo (tests validation warnings)
└── README.md                                # Attribution, CC0/CC-BY licenses, & fixture usage notes
```

> **Note on Ceiling Stress-Test Files:** Large (~512 MB) WAV files are **never** committed to Git. Instead, a lightweight Dart/FFmpeg helper script (`tool/generate_stress_wav.dart`) generates a synthetic **512 MB (~95-minute mono)** WAV file locally on demand for pre-release stress testing.

---

## 6.4 Core Test Cases Matrix (v0.1 – v1.0)

| Test ID | Layer | Linked UC / FR | Scenario & Expected Result |
| :--- | :--- | :--- | :--- |
| **TC-01** | Unit / E2E | `UC-01` / `FR-01`, `FR-02` | **Valid Audio Import:** Import `valid_gray_treefrog_15s.wav` and attach site/GPS metadata. Verify UUIDv4 primary key, `sync_status = local_only`, and accurate duration/sample rate in SQLite. |
| **TC-02** | Unit / E2E | `UC-01 A1, A2` / `FR-01` | **Corrupted, Unsupported, & Oversized (>512 MB) Files:** Import a batch containing a valid WAV, `edge_corrupted_header.wav`, `edge_unsupported.txt`, and a simulated >512 MB file. Verify valid WAV imports cleanly, invalid files are skipped with warnings, and the >512 MB file triggers the friendly Audacity-splitting tutorial prompt. |
| **TC-03** | Unit | `UC-02` / `FR-08`, `FR-09` | **API Port Contract Parsing:** Feed `valid_gray_treefrog_response.json` into `AudioAnalysisPort`. Verify `KNOWN` segments resolve to local species via `scientific_name`/`gbif_taxon_key` and `UNKNOWN_FROG` segments store `species_id = null`. |
| **TC-04** | Unit | `UC-02 A2` / `FR-08` | **Engine Failure & Timeout:** Use `mocktail` to simulate HTTP 500, timeout, and `malformed_engine_response.json`. Verify app does not crash, logs technical details, and displays a recovery prompt to switch to Mock Engine. |
| **TC-05** | Golden / Widget | `UC-02` / `FR-03`, `FR-04` | **Spectrogram & Highlight Rendering:** Render `valid_gray_treefrog_15s.wav` with 1 Known (Green) and 1 Unknown (Amber) segment. Verify visual output matches golden snapshot and frequency axis aligns with 1.8–2.6 kHz ground truth. |
| **TC-06** | Widget / E2E | `UC-04` / `FR-07` | **Manual Verification & Re-Label:** Confirm a Known segment, reject a false positive, and add notes to an Unknown segment. Verify SQLite `updated_at` updates and Library counts refresh immediately. |
| **TC-07** | E2E | `UC-04 A1`, `UC-07` / `FR-14` | **Promote Unknown to New Species:** Click *"Promote Unknown to New Species"* from Modal B. Verify Modal D opens pre-filled with the segment's frequency band and clipped exemplar audio, saves to SQLite + `media/`, and updates the segment's label. |
| **TC-08** | Unit / Widget | `UC-07 A1, A2` / `FR-14` | **Species Deduplication & Archiving:** Attempt to create a duplicate `scientific_name` (verify warning). Archive a species linked to existing detections (verify `is_archived = true`, hidden from active pickers, historical detections remain intact). |
| **TC-09** | Unit / E2E | `UC-08` / `FR-15` | **`.frogpack.zip` & CSV Import + Conflict Resolution:** Import `sample_species_pack.frogpack.zip`, then import `conflict_species_pack.frogpack.zip`. Verify Import Preview accurately counts new vs. matching species and executes **Skip**, **Update Empty**, and **Overwrite** rules deterministically. |
| **TC-10** | Unit | `UC-08 A3` / `FR-15` | **Malformed Species Pack Handling:** Import `malformed_missing_media.frogpack.zip`. Verify exact row/filename warnings appear in preview without crashing or corrupting existing SQLite tables. |
| **TC-11** | Unit / E2E | `UC-05` / `FR-11` | **CSV & JSON Detection Export:** Export verified detections to CSV. Verify UTF-8 encoding, clean headers, proper escaping of commas/quotes in habitat notes, and zero network calls. |
| **TC-12** | E2E | `UC-05` / `FR-16` | **Full Workspace `.zip` Backup:** Trigger *"Backup Workspace (.zip)"* in Settings. Verify generated `.zip` is valid, contains both the `.sqlite` database and all referenced `media/` files, and can be cleanly restored. |

---

## 6.5 CI/CD Quality Gates & PR Definition of Done

### Automated GitHub Actions Pipeline (`.github/workflows/ci.yml`)
Every Pull Request targeting `main` automatically executes on the active desktop OS runner (**Windows** in Phases 1–4; expanded to **Windows, macOS, and Linux** in Phase 5):
1. `dart format --output=none --set-exit-if-changed .`
2. `flutter analyze --fatal-infos`
3. `flutter test --coverage` (uploads `lcov.info` and verifies at least 80% coverage on `lib/data/` and `lib/core/`)
4. Desktop release-mode compilation check (`flutter build windows` in Phases 2–4; + `macos` / `linux` in Phase 5) to catch native plugin regressions early.

> **CI Cadence Policy:** Nightly scheduled builds are intentionally **disabled** during offline Phases 1–2 to keep CI lean and focused on Pull Requests and release tags. Nightly automated builds are activated in **Phase 3 (`v1.5`)** once live cloud/community services are running.

### Pull Request "Definition of Done"
A Pull Request may only be merged when all of the following are satisfied:
*   All GitHub Actions CI checks pass green on target OS runners.
*   New features include unit and/or widget tests; bug fixes include a regression test proving the bug cannot silently return.
*   Any user-facing workflow change updates the relevant file in `docs/user_guide/`.
*   Any change to the analysis interface or Species Pack schema updates `API_CONTRACT.md` or `SPECIES_PACK_SPEC.md` along with their contract tests.

---

## 6.6 Performance & Stress Benchmarks (v1.0 SLAs)

Executed prior to tagging any minor or major release using `tool/generate_stress_wav.dart`:

| Benchmark | Test Condition | Pass Threshold (SLA) |
| :--- | :--- | :--- |
| **Max-Size WAV Ingestion** | **512 MB**, 44.1 kHz, 16-bit mono WAV (~95 minutes) | Metadata parsed & saved in **under 2.0 seconds**; UI remains responsive (no main-thread jank). |
| **Spectrogram Pan & Zoom** | Scrolling/zooming across a **512 MB** WAV | Sustained **55–60 FPS**; peak RAM usage remains **under 600 MB** (chunked Isolate decoding). |
| **Species Pack Import** | `.frogpack.zip` containing 200 species + 200 JPEGs | Validated, extracted, and committed to SQLite in **under 5.0 seconds** off the main thread. |
| **Workspace `.zip` Backup** | SQLite DB (10,000 segments) + 200 MB `media/` | Archive created without locking UI; valid checksum verified on completion. |

---

## 6.7 Biologist User Acceptance Testing (UAT #1 — v1.0 Windows Release)

Before tagging `v1.0.0`, at least 1–2 biologist researchers (who are not software engineers) complete the following hands-on script on a Windows computer with **Wi-Fi / Ethernet disconnected** to prove true offline readiness.

### UAT #1 Checklist

| # | Biologist Task | Pass Criteria | Result |
| :--- | :--- | :--- | :--- |
| **1** | **Zero-Code Install:** Install Froggy Calls using the Windows installer and open `00_QUICKSTART.md` (or In-App Help). | Researcher launches the app without touching Git, a terminal, or asking a developer for help. | `[ ] Pass / [ ] Fail` |
| **2** | **Field Audio Import & Limit Check:** Drag-and-drop 2–3 real recordings (under 512 MB) and test dropping one oversized (>512 MB) file. | Valid files import cleanly; oversized file shows a clear, helpful link to the Audacity splitting tutorial. | `[ ] Pass / [ ] Fail` |
| **3** | **Spectrogram & Call Review:** Run the Mock Engine, zoom into a highlighted segment, and jump between Known/Unknown calls. | Spectrogram is clear and legible; jumping between calls feels faster than manually scrubbing raw audio. | `[ ] Pass / [ ] Fail` |
| **4** | **Build a Custom Frog Profile:** Promote an `UNKNOWN_FROG` segment into a new species profile and attach a local photo. | Researcher completes Modal D intuitively; new frog appears immediately in the Species Guide and Re-Label picker. | `[ ] Pass / [ ] Fail` |
| **5** | **Species Pack Exchange:** Download `species_template.csv`, add 2 regional frogs in Excel/LibreOffice, and import it back into the app. | Import Preview clearly explains what will be added; both frogs appear in the catalog without errors. | `[ ] Pass / [ ] Fail` |
| **6** | **Research Export:** Export verified detections to CSV and open the file in Excel, R, or QGIS. | Columns, timestamps, scientific names, and coordinates import cleanly with zero manual reformatting. | `[ ] Pass / [ ] Fail` |
| **7** | **Workspace Backup:** Run *"Backup Workspace (.zip)"* from Settings. | Researcher locates the single `.zip` backup file and understands how to archive a field season. | `[ ] Pass / [ ] Fail` |
| **8** | **User Guide Clarity:** Review `docs/user_guide/` (including the Audacity tutorial) for confusing terms. | Zero unexplained software jargon (e.g., no raw SQL, JSON, or Git terminology). | `[ ] Pass / [ ] Fail` |

---

## 6.8 Future Phase QA Roadmap (Phases 3–6)

*   **Phase 3 (`v1.5` — Community & Online):** Activate **nightly automated CI builds**; add sync-conflict resolution tests (concurrent edits to the same UUID), taxonomic merge tests across community `.frogpack.zip` versions, intermittent-network/offline-recovery tests, and **Biologist UAT #2**.
*   **Phase 4 (`v2.0` — Automated ML Engine):** Introduce an ML benchmark suite measuring **precision, recall, F1 score, and inference latency** against Phase 3's community-verified ground-truth recordings, ensuring zero regressions to `API_CONTRACT.md`.
*   **Phase 5 (`v2.5` — macOS & Linux Desktop):** Expand GitHub Actions CI matrix to macOS and Linux; run full E2E integration tests (Offline + Community + ML) and native audio/file-picker verification on both OSes.
*   **Phase 6 (`v3.0` — Mobile Expansion):** Add responsive mobile golden tests, background audio recording and battery-drain tests, and physical iOS/Android field trials in zero-connectivity wetland environments.