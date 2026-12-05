# Froggy Calls — Quickstart Guide for Biologists

Welcome to **Froggy Calls**! This guide helps you install the app, import your first wetland audio recording, inspect frog calls on the spectrogram, and export clean spreadsheets—without needing any programming or command-line experience.

---

## 1. Installing on Windows

1. Download the latest **Froggy Calls Windows Installer** (or portable `.zip`) from the **GitHub Releases** page.
2. Open the installer (or extract the `.zip` folder and double-click `froggy_calls.exe`).
3. Froggy Calls works **100% offline**—no account, login, or internet connection is required.

> **Where your research data lives:** All frog species profiles, verified detections, photos, and logs are saved safely on your computer under `%LOCALAPPDATA%\FroggyCalls\`.

---

## 2. Your First 3-Minute Workflow

1. **Import an Audio File (`Library`):**
   - Click **Import Audio Files** or drag and drop a `.wav`, `.flac`, `.mp3`, or `.ogg` file (up to **512 MB** per file) onto the Library window.
   - Enter your study site name and notes, then click **Save & Analyze Now**.
2. **Inspect Calls (`Workspace`):**
   - The top strip shows the **Waveform** and the main window shows the **Spectrogram**.
   - **Green boxes** highlight recognized frog species; **Amber boxes** highlight **Unknown Frog** calls worth reviewing.
   - Click any entry in the **Segment Jump List** on the right to jump straight to that call without listening to silent audio.
3. **Verify or Build Species (`Species`):**
   - Click the edit icon next to a call to **Confirm**, **Re-Label**, **Reject**, or **Promote Unknown to New Species**.
4. **Export for Excel, R, or GIS (`Export`):**
   - Click **Export** in the Workspace or Library to save a UTF-8 **CSV** or **JSON** table of your detections.
