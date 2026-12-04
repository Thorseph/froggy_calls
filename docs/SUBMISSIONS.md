# Submitting Bugs, Feature Ideas, & Contributions to Froggy Calls

**Target Repository Path:** `docs/SUBMISSIONS.md`

Whether you are a field biologist who ran into an unexpected crash, a UAT tester sharing field feedback, or a software engineer ready to submit code, this guide explains **where** to go and **what** to include so your submission can be reviewed quickly.

> **No coding or Git experience is required** to report a bug, suggest a feature, or ask a question! Everything happens through simple web forms right in your browser on GitHub.

---

## 1. Quick Routing Guide: Where Should I Submit?

| What You Want to Do | Where to Go on GitHub | Template / Form Used |
| :--- | :--- | :--- |
| **Report a bug or crash** in the desktop app | **Issues** → **New Issue** → **Bug Report** | `.github/ISSUE_TEMPLATE/bug_report.yml` |
| **Suggest a new feature** or workflow improvement | **Issues** → **New Issue** → **Feature Request** | `.github/ISSUE_TEMPLATE/feature_request.yml` |
| **Report a Species Pack / CSV problem** (`.frogpack.zip`, `species_template.csv`, taxonomic matching) | **Issues** → **New Issue** → **Species Pack / Catalog Issue** | `.github/ISSUE_TEMPLATE/species_pack_issue.yml` |
| **Share Biologist UAT feedback** or ask a how-to question | **Discussions** tab *(or **Issues** for specific UAT bugs)* | GitHub Discussions *(linked from the Issue Chooser)* |
| **Submit code or documentation changes** | **Pull Requests** → **New Pull Request** | `.github/PULL_REQUEST_TEMPLATE.md` |

---

## 2. Before You Submit (2-Minute Checklist)

1.  **Check the Biologist User Guide (`docs/user_guide/`):** Common questions—such as splitting recordings larger than **512 MB** in Audacity (`01_AUDIO_PREP.md`) or formatting `species_template.csv` (`05_MANAGING_SPECIES_CATALOG.md`)—are already answered there.
2.  **Search Existing Issues:** Use the search bar at the top of the **Issues** tab to see if someone has already reported the same bug or suggested the same idea. If you find a match, add a 👍 reaction or comment with your extra details instead of opening a duplicate.
3.  **Check the Roadmap (`docs/developer/02_project_roadmap.md`):** Features like Online Community Sync (`Phase 3 / v1.5`), Automated ML Models (`Phase 4 / v2.0`), macOS/Linux builds (`Phase 5 / v2.5`), and Mobile (`Phase 6 / v3.0`) are already planned on the roadmap.

---

## 3. How to Submit an Issue (Step-by-Step)

1.  Go to the **Froggy Calls** GitHub repository and click the **Issues** tab near the top of the page.
2.  Click the green **New Issue** button.
3.  Choose the form that best fits your submission from the Issue Chooser menu:

### Option A: Bug Report (`bug_report.yml`)
Use this when something crashes, freezes, displays wrong data, or fails to import/export. The form will ask you for:
*   **App Version & Operating System:** e.g., `Froggy Calls v1.0.0` on `Windows 11`.
*   **Audio File Details (if applicable):** File format (`WAV`, `MP3`, `FLAC`, `OGG`) and approximate file size (e.g., `320 MB`).
*   **Steps to Reproduce:** A short numbered list of what you clicked before the problem happened.
*   **Expected vs. Actual Behavior:** What you thought would happen vs. what actually happened.
*   **Screenshots or Error Logs (Optional):** You can drag and drop screenshots or recent log files directly into the form. To find your app logs on Windows, open **Settings → Open Logs Folder** inside Froggy Calls (stored in `%LOCALAPPDATA%\FroggyCalls\logs\`). *(Please do not upload private/sensitive GPS coordinates if your study site is protected.)*

### Option B: Feature Request (`feature_request.yml`)
Use this to suggest a new tool, visualization, or workflow improvement. The form will ask you for:
*   **The Bioacoustics Workflow Problem:** Describe *what you are trying to accomplish* in your research (e.g., *"I need to filter calls by temperature or nocturnal window"*), not just a UI button.
*   **Proposed Solution:** How you imagine the feature working inside Froggy Calls.
*   **Workarounds:** How you currently handle this task (e.g., in Excel, R, or Audacity).

### Option C: Species Pack / Catalog Issue (`species_pack_issue.yml`)
Use this for issues with `.frogpack.zip` archives, `species_template.csv` imports, missing media warnings, or scientific-name/GBIF/AmphibiaWeb deduplication.
*   Include the **conflict rule** you selected (**Skip**, **Update Empty**, or **Overwrite**), any exact warning text shown in the Import Preview, and (if possible) a sanitized sample row from your CSV or JSON.
*   For technical format details, see `docs/developer/SPECIES_PACK_SPEC.md`.

---

## 4. Submitting Biologist UAT Feedback

During pre-release User Acceptance Testing (e.g., **Biologist UAT #1** for `v1.0`), findings feed directly into this same GitHub workflow:
*   File any blocking crashes or data bugs using the **Bug Report** form and note `UAT` in the title.
*   Post general usability impressions, spectrogram readability notes, or User Guide suggestions in **GitHub Discussions**.

---

## 5. How to Submit Code or Documentation (Pull Requests)

If you are contributing code, tests, or documentation edits:
1.  Follow the local setup, Drift `build_runner` policy, and architectural guardrails in **`CONTRIBUTING.md`**.
2.  Push your feature or fix branch to your fork and open a **Pull Request** against `main`.
3.  Complete the pre-filled checklist from **`.github/PULL_REQUEST_TEMPLATE.md`** (linked issue number, `dart format`, `flutter analyze`, `flutter test`, and any `docs/user_guide/` updates).
4.  Ensure all automated GitHub Actions CI checks pass before requesting review.

---

## 6. What Happens After You Submit?

Maintainers review new issues and apply triage labels (such as `bug`, `enhancement`, `species-pack`, or a target roadmap phase like `phase-2-v1.0` or `phase-3-community`). If we need a bit more detail to reproduce a bug, we will leave a friendly follow-up comment on your issue.

Thank you for helping improve **Froggy Calls** for the amphibian research community! 🐸