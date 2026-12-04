# Contributing to Froggy Calls

Thank you for your interest in contributing to **Froggy Calls**! Whether you are fixing a bug, adding a Flutter UI feature, building an amphibian ML adapter, or improving the Biologist User Guide, we are glad you are here.

This project is built as a **legacy-ready open-source codebase**: clarity, testability, and plain-language documentation are just as important as the code itself. Please review our **`CODE_OF_CONDUCT.md`** before participating.

---

## 1. Ways to Contribute

*   **Code & Architecture:** Flutter desktop features, Drift/SQLite persistence, `fftea` spectrogram optimizations, or `.frogpack.zip` tooling.
*   **Audio-Matching Engines:** Local HTTP/REST or ML adapters implementing `docs/developer/API_CONTRACT.md`.
*   **Biologist Documentation:** Improving jargon-free guides, tutorials, or screenshots in `docs/user_guide/`.
*   **Bug Reports, Feature Ideas & UAT Feedback:** Submitting structured GitHub Issues or Discussions (see **`docs/SUBMISSIONS.md`**).

---

## 2. Development Environment Setup (Windows v1.0 Target)

> **Note:** Phases 1–4 (`v0.1`–`v2.0`) target **Windows Desktop** first. Native macOS and Linux build instructions will be added in Phase 5 (`v2.5`).

### 2.1 What You Need to Install

| Tool | Why It Is Needed | Official Download Link |
| :--- | :--- | :--- |
| **Git** | Version control for cloning the repo, creating branches, and submitting Pull Requests. | [git-scm.com/downloads](https://git-scm.com/downloads) |
| **Flutter SDK (Stable)** | Core UI framework and Dart SDK used to build, test, and run Froggy Calls. | [docs.flutter.dev — Install on Windows (Desktop)](https://docs.flutter.dev/get-started/install/windows/desktop) |
| **Visual Studio 2022 (Community)** | Required by Flutter to compile native Windows desktop binaries. During installation, you **must** check the **"Desktop development with C++"** workload. | [visualstudio.microsoft.com/downloads](https://visualstudio.microsoft.com/downloads/) |
| **Visual Studio Code (VS Code)** | Recommended lightweight IDE with workspace extension auto-prompts (`.vscode/extensions.json`). | [code.visualstudio.com](https://code.visualstudio.com/) |

#### Optional Supporting Utilities
*   **DB Browser for SQLite** ([sqlitebrowser.org](https://sqlitebrowser.org/)) — Helpful for inspecting local `.sqlite` database files outside the app during debugging.
*   **Audacity** ([audacityteam.org](https://www.audacityteam.org/)) & **FFmpeg** ([ffmpeg.org/download.html](https://ffmpeg.org/download.html)) — Useful for trimming test frog clips, verifying spectrogram frequencies, and testing the >512 MB splitting workflow.

### 2.2 Where to Run Commands
All commands below can be run in either:
*   **VS Code's Integrated Terminal** *(recommended)*: Open the `froggy_calls` folder in VS Code and press `` Ctrl + ` `` (or go to **Terminal → New Terminal**).
*   **Windows Terminal / PowerShell**: Navigate to your project directory using `cd path\to\froggy_calls`.

Unless otherwise noted, **run all `flutter` and `dart` commands from the root directory of the repository** (the folder containing `pubspec.yaml`).

### 2.3 Step-by-Step Setup & Verification

1. **Verify Your Flutter & Windows Toolchain** *(run anywhere)*:
   ```bash
   flutter config --enable-windows-desktop
   flutter doctor
   ```
   Confirm that **Flutter**, **Windows Version**, **Visual Studio — develop Windows apps**, and **VS Code** all show green checkmarks.

2. **Fork & Clone the Repository**:
   ```bash
   git clone https://github.com/<your-username>/froggy_calls.git
   cd froggy_calls
   ```

3. **Open in VS Code & Install Recommended Extensions**:
   Run `code .` from the terminal (or **File → Open Folder**) and click **Install All** when prompted for `.vscode/extensions.json`.

4. **Install Dependencies & Generate Drift Code** *(run from `froggy_calls/` root)*:
   ```bash
   flutter pub get
   dart run build_runner build --delete-conflicting-outputs
   ```
   > **Drift Codegen Policy:** Generated `*.g.dart` files are **ignored in Git** (`.gitignore`). Always run `build_runner` after cloning or editing Drift table definitions; GitHub Actions CI runs this step automatically before testing.

5. **Verify Your Local Baseline** *(run from `froggy_calls/` root)*:
   ```bash
   dart format --output=none --set-exit-if-changed .
   flutter analyze
   flutter test
   ```

6. **Launch the Desktop App** *(run from `froggy_calls/` root)*:
   ```bash
   flutter run -d windows
   ```

---

## 3. Architectural Guardrails

*   **Keep Business Logic Platform-Agnostic:** Use Dart's `path` package (never hardcoded `\` separators) and `path_provider` for runtime directories (`%LOCALAPPDATA%\FroggyCalls\` on Windows) so Phase 5 (macOS/Linux) stays smooth.
*   **Offload Heavy Work from the UI Thread:** Audio decoding, FFT/spectrogram math, `.frogpack.zip` extraction, and database I/O must run in background Dart Isolates so the UI stays at 60 FPS up to the **512 MB** file limit.
*   **Sync-Ready Database Records:** All Drift SQLite tables must use client-generated **UUIDv4** primary keys alongside `created_at`, `updated_at`, and `sync_status` fields. Store photos/audio in the managed `media/` folder, never as SQLite BLOBs.
*   **Respect the Contracts:** Never break `AudioAnalysisPort` (`docs/developer/API_CONTRACT.md`) or the Species Pack format (`docs/developer/SPECIES_PACK_SPEC.md`) without updating the spec version and contract tests.

---

## 4. Branching & Commit Conventions

*   Branch off `main` with a clear prefix (`feat/`, `fix/`, `docs/`), e.g., `feat/species-profile-editor` or `fix/wav-512mb-limit-banner`.
*   Use concise Conventional Commits, e.g., `feat(species): add promote-from-unknown shortcut to Modal D`.

---

## 5. Pull Request "Definition of Done"

Before marking a Pull Request ready for review, complete `.github/PULL_REQUEST_TEMPLATE.md` and verify that:
1.  `dart format`, `flutter analyze`, and `flutter test` pass locally.
2.  New features include unit/widget tests (80%+ logic coverage target); bug fixes include a regression test.
3.  User-facing changes update `docs/user_guide/`; API/Species Pack changes update `API_CONTRACT.md` or `SPECIES_PACK_SPEC.md`.
4.  All automated GitHub Actions CI checks pass on the target Windows runner.

---

## 6. Reporting Bugs, Suggesting Features, & Asking Questions

We use structured browser forms so both biologists and developers can submit clear reports without writing raw Markdown. See **`docs/SUBMISSIONS.md`** for the full step-by-step guide:

*   **Bug Report:** Open **Issues → New Issue → Bug Report** (`.github/ISSUE_TEMPLATE/bug_report.yml`) — include your OS, app version, audio format/size, and optional logs from **Settings → Open Logs Folder**.
*   **Feature Request:** Open **Issues → New Issue → Feature Request** (`.github/ISSUE_TEMPLATE/feature_request.yml`).
*   **Species Pack / CSV Issue:** Open **Issues → New Issue → Species Pack / Catalog Issue** (`.github/ISSUE_TEMPLATE/species_pack_issue.yml`).
*   **General Q&A & Bioacoustics Workflows:** Post in **GitHub Discussions**.

Thank you for helping make amphibian bioacoustics more accessible! 🐸