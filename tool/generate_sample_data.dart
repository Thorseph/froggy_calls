import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Generates deterministic CC0 1.0 sample fixtures in `sample_data/` for
/// offline demos and QA verification (`06_qa_and_testing.md` §6.3).
Future<void> main() async {
  const outDir = 'sample_data';
  await Directory(outDir).create(recursive: true);

  // 1. 6-second synthetic chorus (16 kHz mono WAV, ~192 KB)
  await File('$outDir/sample_frog_chorus.wav').writeAsBytes(
    _buildChorusWav(sampleRate: 16000, durationSec: 6.0),
  );

  // 2. Deterministic sidecar override
  await File('$outDir/sample_frog_chorus.mock.json').writeAsString(
    const JsonEncoder.withIndent('  ').convert({
      'contract_version': '1.0',
      'engine_name': 'mock-frog-matcher',
      'engine_version': '0.1.0',
      'audio_file_id': 'sample-chorus-001',
      'detections': [
        {
          'segment_id': 'a1b2c3d4-0001-4000-8000-000000000001',
          'start_sec': 0.8,
          'end_sec': 2.2,
          'classification_type': 'KNOWN',
          'scientific_name': 'Dryophytes versicolor',
          'gbif_taxon_key': '2427545',
          'confidence': 0.94,
          'low_freq_hz': 1800,
          'high_freq_hz': 2600,
          'metadata': {'note': 'Synthetic Gray Treefrog trill fixture'},
        },
        {
          'segment_id': 'a1b2c3d4-0002-4000-8000-000000000002',
          'start_sec': 3.2,
          'end_sec': 4.4,
          'classification_type': 'UNKNOWN_FROG',
          'scientific_name': null,
          'gbif_taxon_key': null,
          'confidence': 0.79,
          'low_freq_hz': 950,
          'high_freq_hz': 1400,
          'metadata': {'note': 'Synthetic Unknown harmonic pulse fixture'},
        },
      ],
      'metadata': {'processing_time_ms': 12},
    }),
  );

  // 3. 5-second digital silence WAV (16 kHz mono, ~160 KB)
  await File('$outDir/silence_test_5s.wav').writeAsBytes(
    _buildSilenceWav(sampleRate: 16000, durationSec: 5.0),
  );

  // 4. Corrupted/truncated WAV header fixture
  await File('$outDir/malformed_header.wav').writeAsBytes([
    0x52,
    0x49,
    0x46,
    0x46,
    0x00,
    0x00,
    0x00,
    0x00,
    0x42,
    0x41,
    0x44,
    0x21,
  ]);

  // 5. Starter 2-species .frogpack.zip
  final archive = Archive();
  final manifest = const JsonEncoder.withIndent('  ').convert({
    'spec_version': '1.0',
    'pack_id': '9f8e7d6c-5b4a-4321-8765-abcdef012345',
    'name': 'Starter North American Anurans (Sample Pack)',
    'description': 'Lightweight CC0 sample pack matching SPECIES_PACK_SPEC.md.',
    'region_codes': ['US-TX', 'US-EAST'],
    'author': 'Froggy Calls Contributors',
    'license': 'CC0-1.0',
    'created_at': '2026-12-04T00:00:00Z',
    'species_count': 2,
  });
  final species = const JsonEncoder.withIndent('  ').convert({
    'spec_version': '1.0',
    'species': [
      {
        'species_uuid': '550e8400-e29b-41d4-a716-446655440101',
        'scientific_name': 'Dryophytes versicolor',
        'common_names': ['Gray Treefrog', 'Eastern Gray Treefrog'],
        'family': 'Hylidae',
        'external_ids': {'gbif_taxon_key': '2427545', 'amphibiaweb_id': '1076'},
        'call_profile': {
          'low_freq_hz': 1800,
          'high_freq_hz': 2600,
          'description':
              'Short, melodic, bird-like trill lasting 0.5-1.5 seconds',
        },
        'geolocation': {
          'regions': ['US-TX', 'US-EAST'],
          'habitat_notes':
              'Deciduous forests, wooded wetlands, and vernal pools',
        },
      },
      {
        'species_uuid': '550e8400-e29b-41d4-a716-446655440102',
        'scientific_name': 'Lithobates catesbeianus',
        'common_names': ['American Bullfrog'],
        'family': 'Ranidae',
        'external_ids': {'gbif_taxon_key': '2427091', 'amphibiaweb_id': '5006'},
        'call_profile': {
          'low_freq_hz': 200,
          'high_freq_hz': 1400,
          'description': 'Deep, resonant low-frequency bellow ("jug-o-rum")',
        },
        'geolocation': {
          'regions': ['US-TX', 'US-EAST'],
          'habitat_notes':
              'Permanent ponds, lakes, marshes, and slow-moving streams',
        },
      },
    ],
  });
  archive.addFile(
    ArchiveFile('manifest.json', manifest.length, utf8.encode(manifest)),
  );
  archive.addFile(
    ArchiveFile('species.json', species.length, utf8.encode(species)),
  );
  await File('$outDir/sample_species_pack.frogpack.zip').writeAsBytes(
    ZipEncoder().encode(archive),
  );
  stdout.writeln('Generated all sample_data/ fixtures cleanly.');
}

Uint8List _buildChorusWav(
    {required int sampleRate, required double durationSec}) {
  final n = (sampleRate * durationSec).round();
  final bd = ByteData(44 + n * 2);
  _writeWavHeader(bd, sampleRate, n * 2);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    var val = 0.0;
    if (t >= 0.8 && t <= 2.2) {
      val += 0.55 * math.sin(2 * math.pi * 2150 * t);
    }
    if (t >= 3.2 && t <= 4.4) {
      val += 0.45 * math.sin(2 * math.pi * 1150 * t);
    }
    bd.setInt16(
        44 + i * 2, (val * 28000).round().clamp(-32768, 32767), Endian.little);
  }
  return bd.buffer.asUint8List();
}

Uint8List _buildSilenceWav(
    {required int sampleRate, required double durationSec}) {
  final n = (sampleRate * durationSec).round();
  final bd = ByteData(44 + n * 2);
  _writeWavHeader(bd, sampleRate, n * 2);
  return bd.buffer.asUint8List();
}

void _writeWavHeader(ByteData bd, int sr, int dataBytes) {
  bd.setUint8(0, 0x52);
  bd.setUint8(1, 0x49);
  bd.setUint8(2, 0x46);
  bd.setUint8(3, 0x46);
  bd.setUint32(4, 36 + dataBytes, Endian.little);
  bd.setUint8(8, 0x57);
  bd.setUint8(9, 0x41);
  bd.setUint8(10, 0x56);
  bd.setUint8(11, 0x45);
  bd.setUint8(12, 0x66);
  bd.setUint8(13, 0x6D);
  bd.setUint8(14, 0x74);
  bd.setUint8(15, 0x20);
  bd.setUint32(16, 16, Endian.little);
  bd.setUint16(20, 1, Endian.little);
  bd.setUint16(22, 1, Endian.little);
  bd.setUint32(24, sr, Endian.little);
  bd.setUint32(28, sr * 2, Endian.little);
  bd.setUint16(32, 2, Endian.little);
  bd.setUint16(34, 16, Endian.little);
  bd.setUint8(36, 0x64);
  bd.setUint8(37, 0x61);
  bd.setUint8(38, 0x74);
  bd.setUint8(39, 0x61);
  bd.setUint32(40, dataBytes, Endian.little);
}
