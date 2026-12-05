# Workspace Backups, Logs & Frequently Asked Questions

## 1. Backing Up Your Entire Research Workspace

Your frog catalog, verified detections, photos, and exemplar audio clips live locally under `%LOCALAPPDATA%\FroggyCalls\`.

To create a portable single-file backup (for example at the end of a field season or before switching laptops):
1. Open **Settings** from the left navigation rail.
2. Scroll to **Local Workspace Storage, Backups & Diagnostic Logs**.
3. Click **Backup Workspace (`.zip`)**.
4. Save the `.zip` archive to an external drive or institutional archive. It bundles both `froggy_calls.sqlite` and your managed `media/` folder.

---

## 2. Diagnostic Logs (For Bug Reports)

If Froggy Calls shows an unexpected error:
1. Open **Settings**.
2. Click **Open Logs Folder** (`%LOCALAPPDATA%\FroggyCalls\logs\`).
3. Open `froggy_calls.log` and copy the most recent lines into the **Bug Report** form on GitHub (`docs/SUBMISSIONS.md`).
   * *Privacy reminder:* Double-check that you haven't pasted sensitive study-site GPS coordinates before sharing publicly.

---

## 3. Frequently Asked Questions

* **Does Froggy Calls upload my audio files to the cloud?**
  * **No.** In `v1.0`, Froggy Calls runs 100% offline on your Windows computer.
* **What is the Mock Frog Matcher?**
  * `v1.0` includes a built-in deterministic **Mock Engine** so biologists can test spectrogram navigation, verification, species building, and exports offline before automated ML models arrive in `v2.0` (or while connecting a local Python ML sidecar via Settings).
* **Why can't I delete a frog species I created earlier?**
  * To protect your historical annotations, any species already linked to audio detections is **Archived** instead of hard-deleted. You can view and restore archived species anytime from the **Species Guide** using the **Show Archived** toggle.
