# Sample Bioacoustic Data — Attribution & Licensing

**Target Repository Path:** `sample_data/ATTRIBUTION.md`

While the **Froggy Calls** application source code is licensed under the root `LICENSE` file, all bioacoustic recordings, reference images, and sample Species Packs stored in `sample_data/` are distributed under open scientific data licenses (**CC0 1.0 Universal** or **CC-BY 4.0**). This ensures researchers, students, and contributors can freely run automated QA tests, benchmark spectrogram rendering, and redistribute test fixtures without legal ambiguity.

---

## 1. Committed Sample Fixtures & Provenance

> **Maintainer Note:** Replace `[TBD]` placeholders with the exact author, source URL, and license when committing the corresponding binary audio/image files.

| File Path | Content / Species | Author / Recordist | Source / Repository | License | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `sample_frog_chorus.wav` | Gray Treefrog (*Dryophytes versicolor*) & American Bullfrog (*Lithobates catesbeianus*) | `[TBD — e.g., Recordist Name]` | `[TBD — e.g., iNaturalist / Freesound / Xeno-canto URL]` | `CC0 1.0` or `CC-BY 4.0` | Primary QA & demo chorus clip (mono, 44.1 kHz WAV, < 10 MB). |
| `sample_frog_chorus.mock.json` | Deterministic mock detections for `sample_frog_chorus.wav` | Froggy Calls Contributors | Generated in-repo | `CC0 1.0` | Sidecar override for `MockAudioAnalysisAdapter` (see `API_CONTRACT.md`). |
| `silence_test_5s.wav` | 5-second synthetic digital silence | Froggy Calls Contributors | Generated via Audacity / FFmpeg | `CC0 1.0` | Validates zero-detection UI banner (`detections: []`). |
| `malformed_header.wav` | Intentionally truncated/corrupted WAV header | Froggy Calls Contributors | Generated in-repo | `CC0 1.0` | Validates `UNSUPPORTED_FORMAT` error handling without crashing. |
| `sample_species_pack.frogpack.zip` | Starter 2-species `.frogpack.zip` (`manifest.json`, `species.json`, `media/`) | Froggy Calls Contributors | Generated in-repo | `CC0 1.0` or `CC-BY 4.0` | Matches `SPECIES_PACK_SPEC.md`; used by Modal E & QA tests. |

---

## 2. Guidelines for Adding New Sample Data

If you are contributing a new test recording, reference photo, or sample Species Pack to `sample_data/`:

1.  **Verify Open Licensing:** Only commit media licensed under **CC0 1.0** or **CC-BY 4.0** (compatible with open-source redistribution). Do **not** commit `All Rights Reserved`, `CC-BY-NC` (Non-Commercial), or `CC-BY-ND` (No Derivatives) files.
2.  **Keep Git Repository Size Small:** Trim sample audio clips to **5–30 seconds** (ideally under **5 MB** per file). Full-length field recordings (up to the 512 MB app limit) should be tested locally and never committed to Git.
3.  **Protect Sensitive Amphibian Locations:** Per `CODE_OF_CONDUCT.md`, strip or generalize exact GPS coordinates from audio metadata (`WAV`/`FLAC` tags or sidecar JSON) for any threatened, endangered, or poaching-sensitive species before committing.
4.  **Update This Table:** Every new binary file added to `sample_data/` must include a matching attribution row in Section 1 of the same Pull Request.