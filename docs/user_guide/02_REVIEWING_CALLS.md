# Reviewing Spectrograms & Verifying Frog Calls

The **Analysis Workspace** helps you review hours of wetland audio in minutes—both by jumping straight to detected calls and by manually selecting and labeling individual frog vocalizations down to millisecond precision.

---

## 1. Reading & Navigating the Spectrogram & Waveform

* **Top Strip (Waveform):** Shows loudness over time. Quiet stretches stay flat; loud choruses spike upward and downward.
* **Main Canvas (Spectrogram):**
  * **Horizontal axis:** Time (automatically switches to **milliseconds** as you zoom in, with an `mm:ss.mmm` playhead clock).
  * **Vertical axis:** Pitch / Frequency (default `0–8 kHz`, updating dynamically in `kHz`/`Hz` as you zoom into narrower frequency bands).
  * **Brightness:** Brighter green/yellow streaks show stronger acoustic energy (like a Gray Treefrog's musical trill around `1.8–2.6 kHz` or an American Bullfrog's deep bellow below `1.2 kHz`).
* **Yellow Vertical Line:** Your current playhead cursor.
* **Direct Mouse Scrubbing & Panning:**
  * Click or drag horizontally along the waveform or empty spectrogram space to scrub playback (like YouTube, Kaleidoscope Pro, or BirdNET).
  * Drag the **full-width overview bar** directly below the spectrogram to scrub at `1x` zoom or slide your zoomed window across the recording when zoomed in.
  * When zoomed in vertically on frequency (`Freq > 1x`), **drag vertically (y-axis)** inside the spectrogram—or use the vertical pan bar along the left edge—to pan up and down through frequency bands.
  * Press **Spacebar** anytime (outside text fields) to **Play / Pause**.

---

## 2. Independent Time & Frequency Zoom

* **Time Zoom Slider (top-right of control bar):** Zooms horizontally in stepped increments down to a **50 ms** window for close-up millisecond pulse inspection. You can also **scroll the mouse wheel while hovering over the waveform or time axis**.
* **Freq Zoom Slider (bottom-right of control bar):** Zooms vertically into narrower frequency bands (down to a **500 Hz** band) with higher-resolution FFT detail. You can also **scroll the mouse wheel while hovering over the spectrogram**.
* Hold **Shift + Scroll** (or scroll horizontally) to pan along time.

---

## 3. Color-Coded Call Statuses

Calls are color-coded consistently across the spectrogram boxes, the right-hand **Segment Jump List**, and the expandable **Calls** dropdown in the **Library**:

* **Green (`confirmed`):** Verified frog species identifications.
* **Yellow (`suggested`):** Candidate species detections awaiting biologist review.
* **Orange (`unknown` / `UNKNOWN_FROG`):** Distinct frog-like vocalizations not yet assigned to a cataloged species—ideal for closer listening or promoting to a new species profile.
* **Red (`rejected`):** Segments marked as false positives (wind, rain, insects, or traffic).

---

## 4. Manual Call Selection, Verification & Playback

1. **Select & Label Calls Manually:**
   * Switch the toolbar toggle from **Scrub** to **Select Call** (`|----|`), or hold **Shift + Drag** directly on the spectrogram.
   * Drag a time-frequency box around any vocalization (a live readout shows milliseconds and Hz). Releasing opens the labeling window immediately.
2. **Strict 2D Box Clicking:**
   * Clicking on the spectrogram only opens a call's verification dialog when you click **directly inside the call's 2D frequency-time box (or its label tag)**—clicking in the waveform or empty frequency space above/below simply moves the playhead.
3. **Segment Jump List (Right Sidebar):**
   * Click any call to highlight and play that segment; **click the playing call again to pause** instead of restarting.
   * Clicking a call from a recording's **Calls (N)** dropdown in the **Library** jumps straight to it highlighted in the Workspace without auto-playing.
4. **Verify / Re-Label Window:**
   * Adjust **Playback Speed (`0.5x`, `1.0x`, `1.5x`, `2.0x`)** or click **Play** inside the dialog to inspect fast trills.
   * Choose **Confirmed**, **Suggested**, **Unknown Frog**, or **Rejected**, assign a species (with italicized scientific names), optionally **add the clipped WAV call straight into that frog's Sample Library**, or click **Promote to New Species**.
   * Click **outside the dialog window** anytime to cancel without saving changes.
