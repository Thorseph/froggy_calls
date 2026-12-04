# Froggy Calls — Standardized Species Pack Specification

**Spec Version:** `1.0`  
**Document Version:** 1.0  
**Status:** Draft Baseline  
**Target Repository Path:** `docs/developer/SPECIES_PACK_SPEC.md`

---

## 1. Purpose & Design Goals

Because amphibian diversity spans over 7,600 species and numerous regional call dialects, **Froggy Calls** does not lock biologists into a static, hardcoded catalog. Instead, researchers can manually build frog profiles in-app (`FR-14`) and share or bulk-import regional catalogs using a standardized, portable **Species Pack** (`FR-15`).

The Species Pack format is designed around four core goals:
1.  **Self-Contained Portability:** Bundles structured species metadata together with binary media (reference photos and exemplar call audio) inside a single standard ZIP archive (`.frogpack.zip`) so file links never break when shared across computers.
2.  **Spreadsheet Accessibility:** Supports a plain-text `species.csv` option (and a downloadable `species_template.csv`) so biologists working in Excel or R can prepare species lists without writing JSON.
3.  **Taxonomic Safety:** Deduplicates species using external taxon keys (`gbif_taxon_key`, `amphibiaweb_id`) and normalized `scientific_name` rather than regional common names, preventing catalog pollution when merging packs in `v1.0` or syncing with the community in Phase 3 (`v1.5`).
4.  **Offline-First & Archival:** Uses open, human-readable formats (ZIP, JSON, CSV, JPG/PNG, WAV/MP3/OGG) with zero cloud dependency.

---

## 2. Archive Structure (`.frogpack.zip`)

A valid `.frogpack.zip` is a standard ZIP archive with the following directory layout at its root:

```text
central_texas_anurans.frogpack.zip
├── manifest.json                 # REQUIRED: Pack metadata, schema version, author, license
├── species.json                  # REQUIRED (unless species.csv is provided): Machine-readable catalog
├── species.csv                   # OPTIONAL ALTERNATIVE: Spreadsheet-friendly catalog
└── media/                        # OPTIONAL: Referenced photos and exemplar call audio
    ├── photos/
    │   ├── dryophytes_versicolor.jpg
    │   └── lithobates_catesbeianus.png
    └── reference_audio/
        └── dryophytes_versicolor_trill.wav
```

*   **Precedence Rule:** If a pack contains *both* `species.json` and `species.csv`, **Froggy Calls** reads `species.json` as the authoritative source and ignores `species.csv`.
*   **Standalone CSV Import:** Biologists may also import a standalone `species.csv` file directly (without zipping) via **Modal E: Species Pack Import/Export Wizard**; in that case, media columns are optional and can be attached later in the Species Profile Editor (`Modal D`).

---

## 3. `manifest.json` Schema

Every `.frogpack.zip` must include a UTF-8 `manifest.json` file at the archive root.

```json
{
  "spec_version": "1.0",
  "pack_id": "9f8e7d6c-5b4a-4321-8765-abcdef012345",
  "name": "Central Texas Anurans — Spring Chorus",
  "description": "Reference profiles and mating calls for common frogs and toads of Central Texas wetlands.",
  "region_codes": ["US-TX", "US-OK"],
  "author": "Dr. A. Rivera",
  "institution": "Midwestern State Bioacoustics Lab",
  "license": "CC-BY-4.0",
  "created_at": "2026-12-04T19:00:00Z",
  "species_count": 12
}
```

| Field | Type | Required | Description |
| :--- | :--- | :--- | :--- |
| `spec_version` | `string` | **Yes** | Must be `"1.0"`. Major version mismatches halt import with an upgrade notice. |
| `pack_id` | `string` (UUIDv4) | **Yes** | Unique identifier for the pack (used for versioning in Phase 3). |
| `name` | `string` | **Yes** | Human-readable pack title displayed in the Import Preview. |
| `description` | `string` | No | Brief summary of geographic or taxonomic scope. |
| `region_codes` | `string[]` | No | ISO 3166-2 region codes (e.g., `"US-TX"`) or freeform study-area tags. |
| `author` | `string` | **Yes** | Creator name or lab group. |
| `institution` | `string` | No | University, agency, or conservation organization. |
| `license` | `string` | **Yes** | Open license identifier (e.g., `"CC-BY-4.0"`, `"CC0-1.0"`). |
| `created_at` | `string` (ISO-8601) | **Yes** | UTC timestamp of pack export. |
| `species_count` | `integer` | No | Advisory count of species records in the pack. |

---

## 4. `species.json` Schema

```json
{
  "spec_version": "1.0",
  "species": [
    {
      "species_uuid": "a3f1c9e0-6b4d-4d8a-9c21-8f2b1e0a7712",
      "scientific_name": "Dryophytes versicolor",
      "common_names": ["Gray Treefrog", "Eastern Gray Treefrog"],
      "family": "Hylidae",
      "external_ids": {
        "gbif_taxon_key": "2427545",
        "amphibiaweb_id": "741"
      },
      "call_profile": {
        "low_freq_hz": 1800,
        "high_freq_hz": 2600,
        "description": "Short, resonant musical trill lasting 0.5 to 3 seconds."
      },
      "geolocation": {
        "regions": ["US-TX", "US-OK", "US-EAST"],
        "habitat_notes": "Wooded wetlands, swamps, and temporary vernal pools."
      },
      "media": {
        "primary_photo": "media/photos/dryophytes_versicolor.jpg",
        "reference_audio": "media/reference_audio/dryophytes_versicolor_trill.wav"
      },
      "provenance": {
        "source": "pack_import",
        "author": "Dr. A. Rivera",
        "updated_at": "2026-12-04T19:15:00Z"
      }
    }
  ]
}
```

### Field Validation Rules
*   `scientific_name` (**Required**): Non-empty binomial string (e.g., `"Dryophytes versicolor"`). Trimmed and normalized (case-insensitive) for matching.
*   `species_uuid` (Optional on import): Valid UUIDv4. If omitted, **Froggy Calls** generates a new UUIDv4 upon import.
*   `common_names` (Optional): Array of strings. The first entry is treated as the primary display common name.
*   `call_profile.low_freq_hz` / `high_freq_hz` (Optional): Positive integers in Hz; if both are provided, `high_freq_hz` must be strictly greater than `low_freq_hz`.
*   `media.primary_photo` / `media.reference_audio` (Optional): Relative forward-slash paths inside the ZIP archive (e.g., `media/photos/frog.jpg`).

---

## 5. Spreadsheet-Friendly `species_template.csv` Format

For biologists who maintain species lists in Excel or R, **Modal E** provides a one-click **Download Blank CSV Template** (`species_template.csv`). Files must be UTF-8 encoded with a header row.

### Standard CSV Columns

| Column Name | Required | Format / Example | Notes |
| :--- | :--- | :--- | :--- |
| `scientific_name` | **Yes** | `Dryophytes versicolor` | Primary taxonomic key. |
| `common_names` | No | `Gray Treefrog; Eastern Gray Treefrog` | Semicolon-separated list (`;`). |
| `family` | No | `Hylidae` | Taxonomic family. |
| `gbif_taxon_key` | No | `2427545` | Numeric GBIF backbone taxon key. |
| `amphibiaweb_id` | No | `741` | AmphibiaWeb species identifier. |
| `low_freq_hz` | No | `1800` | Integer in Hz. |
| `high_freq_hz` | No | `2600` | Integer in Hz (`> low_freq_hz`). |
| `call_description` | No | `Short resonant musical trill` | Plain-text description. |
| `regions` | No | `US-TX; US-OK` | Semicolon-separated region codes. |
| `habitat_notes` | No | `Wooded wetlands and vernal pools` | Plain-text ecological notes. |
| `primary_photo` | No | `media/photos/dryophytes_versicolor.jpg` | Relative path inside `.frogpack.zip`. |
| `reference_audio` | No | `media/reference_audio/dryophytes_versicolor_trill.wav` | Relative path inside `.frogpack.zip`. |

---

## 6. Taxonomic Deduplication & Conflict Resolution

When importing a Species Pack, **Froggy Calls** compares each incoming record against the biologist's local SQLite `species` table (including archived species) in the following strict priority order:

1.  **External Taxon Key Match:** Exact match on non-empty `gbif_taxon_key` or `amphibiaweb_id`.
2.  **Scientific Name Match:** Case-insensitive, whitespace-trimmed match on `scientific_name`.
3.  **UUID Match:** Exact match on `species_uuid`.

If a match is found, the record is flagged as an **Existing Match** in the Import Preview Summary (e.g., *"8 new species, 2 existing matches, 1 media warning"*). The biologist selects one of three conflict-resolution rules before confirming:

| Conflict Rule | Behavior on Matched Species |
| :--- | :--- |
| **Skip Existing** *(Default — Safest)* | Leaves the local species record and its media completely untouched. Only net-new species are inserted. |
| **Update Empty Fields Only** | Preserves all existing non-empty local fields, but fills in any blank fields (e.g., adds a missing photo, frequency range, or GBIF key) from the imported pack. |
| **Overwrite Existing** | Replaces local metadata and media with the imported pack's values, while **preserving the local `species_uuid`** so all historical audio detections remain cleanly linked. |

*   **Archived Species Rule:** If an incoming pack matches a locally `archived` species and the user chooses **Update Empty Fields** or **Overwrite**, the app asks whether to un-archive the species or keep it archived.

---

## 7. Security, Media & Validation Constraints

To protect local workspaces and keep the managed `media/` folder healthy, the Species Pack importer enforces the following checks on a background Dart Isolate:

*   **Path Traversal Protection:** Any relative media path containing `..`, leading slashes (`/` or `\`), or Windows drive letters (`C:`) is immediately rejected.
*   **Supported Media Formats:**
    *   **Photos:** `.jpg`, `.jpeg`, `.png`, `.webp` (recommended max: 10 MB per image).
    *   **Reference Audio:** `.wav`, `.mp3`, `.flac`, `.ogg` (recommended max: 25 MB per exemplar clip).
*   **Missing Media Handling:** If a species row references a photo or audio file that is missing from the ZIP archive, the importer logs a **Non-Fatal Warning** in the preview UI, allowing the biologist to still import the text metadata without crashing.
*   **Malformed Rows:** If a CSV row is missing `scientific_name` or has invalid frequency bounds (`low_freq_hz >= high_freq_hz`), that specific row is highlighted with its line number in the preview and skipped if the user proceeds with valid rows.
*   **Managed Media Storage:** On import confirmation, valid media files are copied into the app's managed `media/` directory using sanitized filenames (`<species_uuid>_<asset_type>.<ext>`) and stored as relative paths in SQLite.