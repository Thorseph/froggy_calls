# Exporting Research Data for Excel, R, Python, & GIS

Froggy Calls exports your verified frog detections into standard **UTF-8 CSV** spreadsheets and **JSON** files with zero internet connection required.

---

## 1. How to Export

1. Open either the **Library** (to export across your whole study) or a specific recording in the **Analysis Workspace**.
2. Click **Export** (or **Export Library Data**).
3. Choose your options:
   * **Current Recording Only:** Exports just the active recording, or turn off to export the entire library.
   * **Verified Detections Only:** Recommended for final analyses; turn off if you also want to export unverified suggestions and `UNKNOWN_FROG` segments.
   * **Protect Sensitive Habitat GPS:** Checked by default! When enabled, recordings marked *Location-Sensitive* omit exact `latitude` and `longitude` columns and set `location_redacted = true`.
   * **Format:** Choose **CSV (Excel / R / GIS)** or **JSON (Python)**.
4. Pick a save location on your computer.

---

## 2. Column Guide (CSV Export)

| Column | Description |
| :--- | :--- |
| `detection_uuid`, `recording_uuid` | Unique identifiers for reproducible research joins |
| `recording_title`, `file_name`, `site_name` | Recording title and study site label |
| `recorded_at_utc` | Recording timestamp in UTC (ISO-8601) |
| `latitude`, `longitude`, `location_redacted` | Study-site coordinates (blank when GPS protection is active) |
| `start_sec`, `end_sec` | Call start and end time in seconds |
| `label_status` | `confirmed`, `suggested`, `unknown_frog`, or `rejected` |
| `scientific_name`, `common_name`, `gbif_taxon_key` | Canonical frog taxonomy |
| `min_freq_hz`, `max_freq_hz` | Estimated frequency band in Hertz |
| `confidence`, `source_engine`, `reviewer_notes` | Engine confidence, version tag, and your field notes |
