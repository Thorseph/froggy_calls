# Audio Preparation & Splitting Large Files in Audacity

## 1. Supported Audio Formats & the 512 MB Limit

Froggy Calls `v1.0` supports:
* **WAV** (uncompressed PCM — recommended for crispest spectrograms)
* **FLAC** (lossless compressed audio)
* **MP3** and **OGG** (compressed audio)

Each imported file must be **512 MB or smaller** (roughly **95 minutes** of 44.1 kHz, 16-bit mono WAV audio). Keeping files under 512 MB ensures smooth scrolling and instant spectrogram zooming on standard field laptops.

If your autonomous recorder (such as an AudioMoth or Song Meter) produced an overnight file larger than 512 MB, you can split it into smaller hourly or 60-minute segments in under two minutes using **Audacity** (free, open-source, and offline).

---

## 2. Step-by-Step: Splitting a >512 MB Recording in Audacity

1. **Download & Open Audacity:**
   - Open **Audacity** on your Windows computer (no internet required once installed).
2. **Open Your Large Recording:**
   - Click **File → Open...** and select your large `.wav` file.
3. **Place Split Labels Every 60 Minutes (or ~45 Minutes):**
   - Click **Tools → Regular Interval Labels...** (or **Analyze → Regular Interval Labels...** depending on your Audacity version).
   - Set **Label interval (seconds)** to `2700` (45 minutes — stays comfortably under 512 MB even for stereo WAVs) or `3600` (60 minutes for mono 44.1 kHz WAVs).
   - Set **Label text** to `chunk_` and click **Apply / OK**.
4. **Export All Chunks at Once:**
   - Click **File → Export Multiple...** (in newer Audacity versions: **File → Export Audio → Export Multiple**).
   - **Format:** Choose **WAV (Microsoft) signed 16-bit PCM**.
   - **Split files based on:** Select **Labels**.
   - **Name files:** Select **Numbering before/after Label/Track Name** so timestamps stay in order (e.g., `01_chunk.wav`, `02_chunk.wav`).
   - Click **Export**.
5. **Import the Split Files into Froggy Calls:**
   - Drag and drop all the new `< 512 MB` `.wav` files into the **Froggy Calls Library**.

---

## 3. Field Recording Tips for Clearer Spectrograms

* **Sample Rate:** `44.1 kHz` or `48 kHz` captures all North American and tropical anuran calls (typically `150 Hz` – `8,000 Hz`).
* **Mono vs. Stereo:** Mono recordings use half the disk space of stereo files, allowing nearly twice as much recording time per 512 MB file.
* **Keep Originals Safe:** Never overwrite your raw field SD card files—keep your original unsplit files backed up on an archival drive.
