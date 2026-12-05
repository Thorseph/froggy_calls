import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../repositories/recording_repository.dart';

class InspectedAudioMetadata {
  const InspectedAudioMetadata({
    required this.filePath,
    required this.fileName,
    required this.fileFormat,
    required this.fileSizeBytes,
    this.sampleRateHz,
    this.channels,
    this.bitsPerSample,
    this.durationMs,
    this.dataOffsetBytes,
    this.dataSizeBytes,
    this.audioFormatCode,
    this.recordedAt,
    this.latitude,
    this.longitude,
  });

  final String filePath;
  final String fileName;
  final String fileFormat;
  final int fileSizeBytes;
  final int? sampleRateHz;
  final int? channels;
  final int? bitsPerSample;
  final int? durationMs;
  final int? dataOffsetBytes;
  final int? dataSizeBytes;
  final int? audioFormatCode;
  final DateTime? recordedAt;
  final double? latitude;
  final double? longitude;
}

/// Validates file extension + 512 MB v1.0 limit (`FR-01`) and parses header
/// metadata off the main UI thread (`FR-02`) without loading full audio into RAM.
class AudioFileInspector {
  const AudioFileInspector();

  Future<InspectedAudioMetadata> inspect(File file) async {
    if (!await file.exists()) {
      throw FileSystemException('Audio file does not exist.', file.path);
    }

    final fileName = p.basename(file.path);
    final ext = p.extension(fileName).toLowerCase().replaceFirst('.', '');
    if (!kSupportedAudioFormats.contains(ext)) {
      throw UnsupportedAudioFormatException(ext);
    }

    final fileSize = await file.length();
    if (fileSize > kMaxAudioFileSizeBytes) {
      throw AudioFileTooLargeException(
        fileName: fileName,
        fileSizeBytes: fileSize,
      );
    }

    final path = file.path;
    return Isolate.run(
        () => _inspectSyncInIsolate(path, fileName, ext, fileSize));
  }
}

InspectedAudioMetadata _inspectSyncInIsolate(
  String path,
  String fileName,
  String ext,
  int fileSize,
) {
  final file = File(path);
  final raf = file.openSync(mode: FileMode.read);
  try {
    if (ext == 'wav') {
      return _parseWavHeader(raf, path, fileName, fileSize);
    }
    if (ext == 'flac') {
      return _parseFlacHeader(raf, path, fileName, fileSize);
    }
    if (ext == 'ogg') {
      return _parseOggHeader(raf, path, fileName, fileSize);
    }
    if (ext == 'mp3') {
      return _parseMp3Header(raf, path, fileName, fileSize);
    }
    throw UnsupportedAudioFormatException(ext);
  } finally {
    raf.closeSync();
  }
}

InspectedAudioMetadata _parseWavHeader(
  RandomAccessFile raf,
  String path,
  String fileName,
  int fileSize,
) {
  if (fileSize < 44) {
    throw const UnsupportedAudioFormatException('wav (corrupted header)');
  }
  final riff = raf.readSync(12);
  if (riff.length < 12) {
    throw const UnsupportedAudioFormatException('wav (truncated header)');
  }
  final riffId = ascii.decode(riff.sublist(0, 4), allowInvalid: true);
  final waveId = ascii.decode(riff.sublist(8, 12), allowInvalid: true);
  if (riffId != 'RIFF' || waveId != 'WAVE') {
    throw const UnsupportedAudioFormatException(
        'wav (invalid RIFF/WAVE header)');
  }

  int? audioFormat;
  int? channels;
  int? sampleRateHz;
  int? byteRate;
  int? bitsPerSample;
  int? dataOffset;
  int? dataSize;
  DateTime? recordedAt;

  var offset = 12;
  while (offset + 8 <= fileSize) {
    raf.setPositionSync(offset);
    final chunkHeader = raf.readSync(8);
    if (chunkHeader.length < 8) break;
    final chunkId = ascii.decode(chunkHeader.sublist(0, 4), allowInvalid: true);
    final chunkSize = ByteData.sublistView(chunkHeader, 4, 8).getUint32(
      0,
      Endian.little,
    );
    final payloadStart = offset + 8;

    if (chunkId == 'fmt ' && chunkSize >= 16 && payloadStart + 16 <= fileSize) {
      final fmtBytes = raf.readSync(16);
      final bd = ByteData.sublistView(fmtBytes);
      audioFormat = bd.getUint16(0, Endian.little);
      channels = bd.getUint16(2, Endian.little);
      sampleRateHz = bd.getUint32(4, Endian.little);
      byteRate = bd.getUint32(8, Endian.little);
      bitsPerSample = bd.getUint16(14, Endian.little);
    } else if (chunkId == 'data') {
      dataOffset = payloadStart;
      dataSize = chunkSize;
      // Do not break early only if we want trailing chunks, but data is huge
      // so skip over data payload in O(1) seek.
    } else if (chunkId == 'bext' &&
        chunkSize >= 338 &&
        payloadStart + 338 <= fileSize) {
      // Broadcast Wave Format originationDate (bytes 320..330) + time (330..338).
      final bext = raf.readSync(338);
      final dateStr =
          ascii.decode(bext.sublist(320, 330), allowInvalid: true).trim();
      final timeStr =
          ascii.decode(bext.sublist(330, 338), allowInvalid: true).trim();
      recordedAt = DateTime.tryParse('${dateStr}T${timeStr}Z');
    }

    // Chunks are word-aligned (even byte boundary).
    final paddedSize = chunkSize + (chunkSize.isOdd ? 1 : 0);
    if (paddedSize <= 0 && chunkId != 'data') break;
    final next = payloadStart + paddedSize;
    if (next <= offset) break;
    offset = next;
  }

  if (sampleRateHz == null ||
      sampleRateHz <= 0 ||
      channels == null ||
      channels <= 0 ||
      dataOffset == null ||
      dataSize == null) {
    throw const UnsupportedAudioFormatException('wav (missing fmt/data chunk)');
  }

  final effectiveByteRate = (byteRate != null && byteRate > 0)
      ? byteRate
      : sampleRateHz * channels * ((bitsPerSample ?? 16) ~/ 8);
  final clampedDataSize =
      (dataOffset + dataSize > fileSize) ? (fileSize - dataOffset) : dataSize;
  final durationMs = effectiveByteRate > 0
      ? ((clampedDataSize * 1000) / effectiveByteRate).round()
      : null;

  return InspectedAudioMetadata(
    filePath: path,
    fileName: fileName,
    fileFormat: 'wav',
    fileSizeBytes: fileSize,
    sampleRateHz: sampleRateHz,
    channels: channels,
    bitsPerSample: bitsPerSample,
    durationMs: durationMs,
    dataOffsetBytes: dataOffset,
    dataSizeBytes: clampedDataSize,
    audioFormatCode: audioFormat,
    recordedAt: recordedAt,
  );
}

InspectedAudioMetadata _parseFlacHeader(
  RandomAccessFile raf,
  String path,
  String fileName,
  int fileSize,
) {
  if (fileSize < 42) {
    throw const UnsupportedAudioFormatException('flac (truncated header)');
  }
  final header = raf.readSync(42);
  final magic = ascii.decode(header.sublist(0, 4), allowInvalid: true);
  if (magic != 'fLaC') {
    throw const UnsupportedAudioFormatException('flac (invalid magic bytes)');
  }

  // STREAMINFO block bytes 18..25 contain sample rate (20 bits), channels (3 bits),
  // bits per sample (5 bits), total samples (36 bits).
  final b0 = header[18];
  final b1 = header[19];
  final b2 = header[20];
  final b3 = header[21];
  final sampleRate = (b0 << 12) | (b1 << 4) | ((b2 & 0xF0) >> 4);
  final channels = ((b2 & 0x0E) >> 1) + 1;
  final bps = (((b2 & 0x01) << 4) | ((b3 & 0xF0) >> 4)) + 1;
  final totalSamples = ((b3 & 0x0F) << 32) |
      (header[22] << 24) |
      (header[23] << 16) |
      (header[24] << 8) |
      header[25];

  final durationMs = sampleRate > 0 && totalSamples > 0
      ? ((totalSamples * 1000) / sampleRate).round()
      : null;

  return InspectedAudioMetadata(
    filePath: path,
    fileName: fileName,
    fileFormat: 'flac',
    fileSizeBytes: fileSize,
    sampleRateHz: sampleRate > 0 ? sampleRate : 44100,
    channels: channels,
    bitsPerSample: bps,
    durationMs: durationMs,
  );
}

InspectedAudioMetadata _parseOggHeader(
  RandomAccessFile raf,
  String path,
  String fileName,
  int fileSize,
) {
  if (fileSize < 58) {
    throw const UnsupportedAudioFormatException('ogg (truncated header)');
  }
  final header = raf.readSync(64);
  final magic = ascii.decode(header.sublist(0, 4), allowInvalid: true);
  if (magic != 'OggS') {
    throw const UnsupportedAudioFormatException('ogg (invalid OggS header)');
  }

  int? channels;
  int? sampleRate;
  // Vorbis identification packet starts with 0x01 + "vorbis".
  for (var i = 0; i <= header.length - 16; i++) {
    if (header[i] == 0x01 &&
        ascii.decode(header.sublist(i + 1, i + 7), allowInvalid: true) ==
            'vorbis') {
      channels = header[i + 11];
      sampleRate = ByteData.sublistView(header, i + 12, i + 16).getUint32(
        0,
        Endian.little,
      );
      break;
    }
  }

  return InspectedAudioMetadata(
    filePath: path,
    fileName: fileName,
    fileFormat: 'ogg',
    fileSizeBytes: fileSize,
    sampleRateHz: sampleRate ?? 44100,
    channels: channels ?? 1,
    durationMs: (fileSize * 8 / 128).round(), // Fallback estimate (~128 kbps)
  );
}

InspectedAudioMetadata _parseMp3Header(
  RandomAccessFile raf,
  String path,
  String fileName,
  int fileSize,
) {
  if (fileSize < 16) {
    throw const UnsupportedAudioFormatException('mp3 (truncated file)');
  }
  final head = raf.readSync(fileSize < 4096 ? fileSize : 4096);
  final isId3 =
      head.length >= 3 && head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33;

  // Locate MPEG frame sync 0xFF 0xE0..0xFF.
  var hasMpegSync = false;
  for (var i = 0; i < head.length - 1; i++) {
    if (head[i] == 0xFF && (head[i + 1] & 0xE0) == 0xE0) {
      hasMpegSync = true;
      break;
    }
  }

  if (!isId3 && !hasMpegSync) {
    throw const UnsupportedAudioFormatException(
        'mp3 (invalid MPEG/ID3 header)');
  }

  return InspectedAudioMetadata(
    filePath: path,
    fileName: fileName,
    fileFormat: 'mp3',
    fileSizeBytes: fileSize,
    sampleRateHz: 44100,
    channels: 1,
    durationMs: (fileSize * 8 / 192).round(), // Fallback estimate (~192 kbps)
  );
}
