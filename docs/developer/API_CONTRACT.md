# Froggy Calls — Audio-Matching API Port Contract

**Contract Version:** `1.0`  
**Document Version:** 1.1  
**Status:** Updated Baseline (Strict 1-to-1 HTTP Status Mapping)  
**Target Repository Path:** `docs/developer/API_CONTRACT.md`

---

## 1. Purpose & Architectural Pattern

**Froggy Calls** uses a **Ports and Adapters (Hexagonal)** pattern to decouple the Flutter desktop UI from audio-matching logic. This allows the application to ship with a deterministic offline **Mock Engine** in Phase 2 (`v1.0`) while enabling future contributors or researchers to plug in real amphibian bioacoustics machine-learning models (e.g., Python/PyTorch, TensorFlow, ONNX, or TFLite) without modifying Flutter UI or database code.

### Key Design Guarantees
*   **Canonical Taxonomic Mapping:** Analysis engines never rely on internal SQLite row IDs. Instead, `KNOWN` detections identify frogs by their binomial **`scientific_name`** (e.g., `"Dryophytes versicolor"`) and optional external keys (`gbif_taxon_key`, `amphibiaweb_id`). Froggy Calls resolves these against the biologist's local catalog (including manually built or `.frogpack.zip`-imported species).
*   **Known vs. Unknown Distinction:** Every detected frog vocalization is explicitly classified as either `KNOWN` or `UNKNOWN_FROG`, allowing biologists to isolate novel or uncataloged calls for manual review and Phase 3 community sharing.
*   **Transport Agnostic:** The Dart domain layer depends only on the abstract `AudioAnalysisPort` interface. Concrete adapters can communicate over local HTTP/REST (`localhost`), CLI subprocesses, or in-process FFI/ONNX bindings.
*   **512 MB File Limit Awareness:** In `v1.0`, the Flutter app enforces a **512 MB** per-file limit before invoking the port, and engines may also reject oversized files with `FILE_TOO_LARGE` (`413`).

---

## 2. Dart Domain Interface (`AudioAnalysisPort`)

All analysis adapters live in `lib/data/audio_engine/` and must implement the following Dart interface:

```dart
/// Abstract port for all audio-matching engines in Froggy Calls.
/// Implementations:
/// - MockAudioAnalysisAdapter (v1.0 built-in offline default)
/// - HttpAudioAnalysisAdapter (v1.0 stub / v2.0 local ML sidecar)
abstract class AudioAnalysisPort {
  /// Human-readable engine identifier (e.g., "mock-frog-matcher").
  String get engineName;

  /// Semantic version of the adapter or backing model.
  String get engineVersion;

  /// Verifies that the engine is reachable and supports contract_version "1.0".
  Future<EngineHealthStatus> checkHealth();

  /// Analyzes a local audio file and returns detected known/unknown frog calls.
  /// Throws [AnalysisPortException] on validation, timeout, or engine errors.
  Future<AnalysisResponse> analyzeAudio(AnalysisRequest request);
}
```

### Core Data Transfer Objects (DTOs)

| Class | Key Fields | Notes |
| :--- | :--- | :--- |
| **`EngineHealthStatus`** | `isHealthy` (`bool`), `contractVersion` (`String`), `engineName`, `engineVersion`, `supportedFormats` (`List<String>`), `message` (`String?`) | Used by the **Test Connection** button in Settings (`SCR-04`). |
| **`AnalysisRequest`** | `contractVersion` (`"1.0"`), `audioFileId` (UUIDv4), `audioPath` (`String`), `options` (`AnalysisOptions`), `metadata` (`Map<String, dynamic>`) | `audioPath` points to a local file on disk (no raw audio bytes uploaded over HTTP in `v1.0`). |
| **`AnalysisResponse`** | `contractVersion` (`"1.0"`), `engineName`, `engineVersion`, `audioFileId`, `detections` (`List<DetectionSegmentDto>`), `metadata` (`Map<String, dynamic>`) | Empty `detections: []` is a valid response for silent or non-frog recordings. |
| **`DetectionSegmentDto`** | `segmentId` (UUIDv4), `startSec` (`double`), `endSec` (`double`), `classificationType` (`KNOWN` \| `UNKNOWN_FROG`), `scientificName` (`String?`), `gbifTaxonKey` (`String?`), `confidence` (`double`, `0.0`–`1.0`), `lowFreqHz` (`int?`), `highFreqHz` (`int?`), `metadata` (`Map<String, dynamic>`) | `endSec` must be strictly greater than `startSec`. |

---

## 3. Local HTTP/REST Sidecar Specification (`HttpAudioAnalysisAdapter`)

Future contributors building a Python ML backend (e.g., FastAPI or Flask) should expose two endpoints on `http://127.0.0.1:<port>` (default port: `8765`).

### 3.1 Health Check: `GET /v1/health`
Used by Froggy Calls Settings to verify the local server is running and compatible.

**Response (`200 OK`):**
```json
{
  "status": "ok",
  "contract_version": "1.0",
  "engine_name": "amphibinet-local-cnn",
  "engine_version": "1.2.0",
  "supported_formats": ["wav", "mp3", "flac", "ogg"],
  "max_file_size_mb": 512
}
```

### 3.2 Analyze Audio: `POST /v1/analyze`
Instructs the local engine to analyze an audio file stored on the user's machine.

**Request Headers:**
*   `Content-Type: application/json`
*   `X-Froggy-Contract-Version: 1.0`

**Request Body:**
```json
{
  "contract_version": "1.0",
  "audio_file_id": "550e8400-e29b-41d4-a716-446655440000",
  "audio_path": "C:/Users/Biologist/FieldAudio/wetland_site_04.wav",
  "options": {
    "min_confidence": 0.50,
    "latitude": 33.9137,
    "longitude": -98.4934,
    "recording_date": "2026-05-14"
  },
  "metadata": {
    "sample_rate_hz": 44100,
    "channels": 1,
    "duration_sec": 185.4
  }
}
```

**Success Response (`200 OK`):**
```json
{
  "contract_version": "1.0",
  "engine_name": "amphibinet-local-cnn",
  "engine_version": "1.2.0",
  "audio_file_id": "550e8400-e29b-41d4-a716-446655440000",
  "detections": [
    {
      "segment_id": "a1b2c3d4-0001-4000-8000-000000000001",
      "start_sec": 12.4,
      "end_sec": 15.1,
      "classification_type": "KNOWN",
      "scientific_name": "Dryophytes versicolor",
      "gbif_taxon_key": "2427545",
      "confidence": 0.92,
      "low_freq_hz": 1800,
      "high_freq_hz": 2600,
      "metadata": {}
    },
    {
      "segment_id": "a1b2c3d4-0002-4000-8000-000000000002",
      "start_sec": 44.0,
      "end_sec": 46.8,
      "classification_type": "UNKNOWN_FROG",
      "scientific_name": null,
      "gbif_taxon_key": null,
      "confidence": 0.78,
      "low_freq_hz": 900,
      "high_freq_hz": 1450,
      "metadata": {
        "note": "Strong harmonic pulse; outside model training set"
      }
    }
  ],
  "metadata": {
    "processing_time_ms": 340
  }
}
```

### 3.3 Catalog Resolution Rules (App Side)
When Froggy Calls receives a `KNOWN` detection:
1. The app first attempts to match `gbif_taxon_key` (if provided) against the local SQLite `species` table.
2. If no key match is found, it matches normalized `scientific_name` (case-insensitive, trimmed).
3. If the species is **not yet in the biologist's local catalog**, the app still displays the detection with the returned `scientific_name` and offers a one-click **"Add to Local Species Catalog"** prompt (opening Modal D: Species Profile Editor).

---

## 4. Standardized Error Handling

If an engine cannot process a request, it must return the exact HTTP status code for that failure mode alongside a structured JSON error payload. `HttpAudioAnalysisAdapter` maps these into typed `AnalysisPortException` instances so the UI can display plain-language guidance to biologists.

### Error Response Schema
```json
{
  "contract_version": "1.0",
  "error": {
    "code": "FILE_TOO_LARGE",
    "message": "Audio file exceeds the 512 MB limit for v1.0 analysis.",
    "details": {
      "file_size_mb": 640.2,
      "max_size_mb": 512
    }
  }
}
```

### Standard Error Codes (1-to-1 HTTP Status Mapping)

| HTTP Status | Error Code | Trigger Condition | Expected App UI Behavior |
| :--- | :--- | :--- | :--- |
| **`400` Bad Request** | `INVALID_REQUEST` | Malformed JSON body, missing required fields (`audio_file_id`, `audio_path`), or out-of-range options (e.g., `min_confidence` outside `0.0`–`1.0`). | Log request validation details to local debug log and display a safe error notice to the user. |
| **`404` Not Found** | `FILE_NOT_FOUND` | The local file at `audio_path` does not exist on disk or cannot be read due to OS permissions. | Notify the biologist that the audio file was moved, renamed, or deleted, and prompt to re-link it. |
| **`413` Payload Too Large** | `FILE_TOO_LARGE` | Audio file exceeds the **512 MB** v1.0 limit. | Display plain-language notice with a direct link to the **Audacity Splitting Tutorial** (`01_AUDIO_PREP.md`). |
| **`415` Unsupported Media Type** | `UNSUPPORTED_FORMAT` | Corrupted audio header or unsupported codec. | Show supported file-format guidance (WAV, MP3, FLAC, OGG). |
| **`426` Upgrade Required** | `CONTRACT_VERSION_MISMATCH` | Engine does not support `contract_version: "1.0"`. | Prompt user to update the engine adapter or switch back to the Mock Engine. |
| **`500` Internal Server Error** | `INTERNAL_ENGINE_ERROR` | Unhandled exception inside the ML model or local server. | Display a safe summary to the biologist and write full technical details to the local debug log. |
| **`504` Gateway Timeout** | `ENGINE_TIMEOUT` | Engine analysis exceeds the configured timeout (default: 120s). | Keep UI responsive, log timeout details, and offer **Retry** or **Mock Engine Fallback**. |
| **No HTTP Status (Network Error)** | `ENGINE_UNREACHABLE` | Connection refused or local HTTP server is not running on the configured port. | Show **"Engine Offline"** banner with an **Open Settings** button. |

---

## 5. Built-In `MockAudioAnalysisAdapter` Specification (v1.0)

To support offline UI development, demos, and automated QA (`06_qa_and_testing.md`), **Froggy Calls** ships with `MockAudioAnalysisAdapter` enabled by default in `v1.0`:

*   **Zero External Dependencies:** Runs 100% in-process in Dart with a brief simulated delay (e.g., 250 ms) to test loading indicators.
*   **Sidecar JSON Override:** If a file named `<audio_filename>.mock.json` exists alongside the imported audio (such as in `sample_data/`), the mock adapter parses and returns that exact payload—enabling deterministic golden and E2E tests.
*   **Deterministic Fallback:** For arbitrary user recordings without a sidecar file:
    *   If the filename contains `"silence"`, it returns `detections: []` (validating the zero-detection UI banner).
    *   Otherwise, it deterministically generates 3–5 sample detections (a mix of `KNOWN` calls matching seeded species and `UNKNOWN_FROG` calls) spaced safely within the recording's actual duration.

---

## 6. Versioning & Backwards Compatibility

*   **Minor / Additive Changes (Non-Breaking):** Adding optional fields inside `options` or `metadata` does **not** increment the major contract version. Adapters must ignore unknown JSON keys.
*   **Breaking Changes:** Renaming or removing required fields (`start_sec`, `end_sec`, `classification_type`, `scientific_name`) requires bumping `contract_version` to `"2.0"` and exposing `/v2/analyze` alongside `/v1/analyze` during migration.

---

## 7. Contributor Quickstart: Plugging In a Custom Engine

1. Spin up a local HTTP server (e.g., Python FastAPI) implementing `GET /v1/health` and `POST /v1/analyze` on `http://127.0.0.1:8765`.
2. Open **Froggy Calls** -> **Settings & Engine Config** (`SCR-04`).
3. Switch **Active Engine** from `Mock Frog Matcher` to `Local HTTP Adapter`, enter `http://127.0.0.1:8765`, and click **Test Connection**.
4. Run analysis on `sample_data/sample_frog_chorus.wav` and verify that your returned `KNOWN` and `UNKNOWN_FROG` boxes render on the spectrogram timeline.