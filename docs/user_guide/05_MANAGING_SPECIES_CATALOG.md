# Managing Your Frog Species Catalog & Species Packs

Froggy Calls gives you full control over your regional frog catalog—you can build custom profiles directly inside the app, promote unknown calls into new species, or exchange standardized **Species Packs** with colleagues.

---

## 1. Creating or Editing a Frog Profile

1. Open **Species** in the left navigation rail.
2. Click **New Species Profile** (or select an existing frog and click **Edit Profile**).
3. Fill in:
   * **Common Name** (e.g., *Gray Treefrog*) and **Scientific Name** (e.g., *Dryophytes versicolor*).
   * Optional **Taxonomic Family**, **GBIF Taxon Key**, and **AmphibiaWeb ID** (these prevent duplicates when merging packs from other labs).
   * **Low / High Call Frequency (Hz)** and acoustic/habitat notes.
4. Click **Attach Photo** or **Attach Exemplar Audio** to copy local reference files safely into Froggy Calls' managed `media/` folder.

---

## 2. Promoting an Unknown Call into a New Species

When reviewing an **Amber (`UNKNOWN_FROG`)** call in the Analysis Workspace:
1. Open the verification modal for that segment.
2. Click **Promote to New Species**.
3. Froggy Calls pre-fills the frequency band (and clips the WAV call segment as an exemplar audio clip when available).
4. Enter the frog's name and click **Save Species**—the segment is immediately confirmed and linked!

---

## 3. Importing & Exporting Species Packs (`.frogpack.zip` & CSV)

Click **Import / Export Species Pack** on the Species screen to:
* **Import `.frogpack.zip` or `species.csv`:**
  * Froggy Calls previews how many species are new vs. already in your catalog and flags any missing images before making changes.
  * Choose how to handle duplicates:
    * **Skip Existing (Safest):** Keeps your local notes and media untouched.
    * **Update Empty Fields Only:** Fills in missing photos, frequency bounds, or GBIF keys without overwriting your edits.
    * **Overwrite Existing:** Replaces local metadata with the imported pack while preserving links to your past detections.
* **Download Blank CSV Template:** Saves `species_template.csv` so you can build regional frog lists in Excel, LibreOffice, or R.
* **Export `.frogpack.zip`:** Bundles your active species profiles, photos, and exemplar clips into a single portable archive ready to share with collaborators.
