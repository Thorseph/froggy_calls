# Froggy Calls — Quickstart Guide for Biologists

Welcome to **Froggy Calls**! This guide helps you install the app, import your first wetland audio recording, inspect frog calls on the spectrogram, and export clean spreadsheets—without needing any programming or command-line experience.

---

## 1. Installing on Windows

1. Download the latest **Froggy Calls Windows Installer** (or portable `.zip`) from the **GitHub Releases** page.
2. Open the installer (or extract the `.zip` folder and double-click `froggy_calls.exe`).
3. Froggy Calls works **100% offline**—no account, login, or internet connection is required.

> **Where your research data lives:** All frog species profiles, imported recording copies, verified detections, photos, audio samples, and logs are saved safely on your computer under `%LOCALAPPDATA%\FroggyCalls\`. Moving or deleting an original audio file after importing it will not break your Library.

---

## 2. Your First 3-Minute Workflow

1. **Import an Audio File (`Library`):**
   - Click **Import Audio Files** or drag and drop a `.wav`, `.flac`, `.mp3`, or `.ogg` file (up to **512 MB** per file) onto the Library window.
   - Enter your study site name and notes, then click **Save & Analyze Now** (or **Save to Library** for manual call labeling).
   - Expand **Calls (N)** on any recording card to preview its color-coded calls and jump straight to a call in the Workspace.
2. **Inspect & Label Calls (`Workspace`):**
   - The top strip shows the **Waveform**, the main window shows the **Spectrogram**, and the full-width bar underneath lets you scrub or pan across the recording.
   - Calls are color-coded by status: **Green** (Confirmed), **Yellow** (Suggested), **Orange** (Unknown Frog), and **Red** (Rejected).
   - Click any entry in the **Segment Jump List** on the right to play that call (click it again to pause), or switch to **Select Call** (`|----|`) / hold **Shift+Drag** to manually highlight and label calls on the spectrogram.
3. **Verify Calls & Build Species Sample Libraries (`Species`):**
   - Click directly inside a call's spectrogram box (or click its edit pencil icon) to **Confirm**, **Re-Label**, **Reject**, save a clipped call to that frog's **Sample Library**, or **Promote to New Species**.
   - Open **Species** → **Sample Library** on any frog card to manage all collected audio samples and star 1 featured playable snippet.
4. **Export for Excel, R, or GIS (`Export`):**
   - Click **Export** in the Workspace or Library to save a UTF-8 **CSV** or **JSON** table of your detections.
