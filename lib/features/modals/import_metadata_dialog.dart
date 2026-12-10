import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/providers/app_providers.dart';
import '../../data/audio_engine/audio_file_inspector.dart';
import '../../data/repositories/recording_repository.dart';

class ImportModalResult {
  const ImportModalResult({
    this.recordingUuid,
    this.analyzeImmediately = false,
    this.openAudacityGuide = false,
  });

  final String? recordingUuid;
  final bool analyzeImmediately;
  final bool openAudacityGuide;
}

/// Modal A: Import & Metadata Dialog (`FR-01`, `FR-02`, `UC-01`).
class ImportMetadataDialog extends ConsumerStatefulWidget {
  const ImportMetadataDialog({
    super.key,
    required this.sourceFile,
  });

  final File sourceFile;

  @override
  ConsumerState<ImportMetadataDialog> createState() =>
      _ImportMetadataDialogState();
}

class _ImportMetadataDialogState extends ConsumerState<ImportMetadataDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _siteController = TextEditingController();
  final _latController = TextEditingController();
  final _lonController = TextEditingController();
  final _notesController = TextEditingController();

  bool _isInspecting = true;
  bool _isSaving = false;
  bool _isLocationSensitive = true;
  InspectedAudioMetadata? _metadata;
  Object? _inspectionError;

  @override
  void initState() {
    super.initState();
    _titleController.text = p.basenameWithoutExtension(widget.sourceFile.path);
    _inspect();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _siteController.dispose();
    _latController.dispose();
    _lonController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _inspect() async {
    try {
      final meta =
          await ref.read(audioFileInspectorProvider).inspect(widget.sourceFile);
      if (!mounted) return;
      setState(() {
        _metadata = meta;
        _isInspecting = false;
      });
    } catch (e) {
      ref.read(appLoggerProvider).warning(
            'Audio inspection failed for "${widget.sourceFile.path}": $e',
            scope: 'ImportMetadataDialog',
          );
      if (!mounted) return;
      setState(() {
        _inspectionError = e;
        _isInspecting = false;
      });
    }
  }

  Future<void> _save({required bool analyzeImmediately}) async {
    final meta = _metadata;
    if (meta == null) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final lat = _latController.text.trim().isEmpty
          ? null
          : double.tryParse(_latController.text.trim());
      final lon = _lonController.text.trim().isEmpty
          ? null
          : double.tryParse(_lonController.text.trim());

      final recordingUuid = const Uuid().v4();
      final managedFile =
          await ref.read(mediaStoreProvider).importLibraryRecordingFile(
                widget.sourceFile,
                recordingUuid: recordingUuid,
              );

      final id = await ref.read(recordingRepositoryProvider).addRecording(
            recordingUuid: recordingUuid,
            title: _titleController.text.trim(),
            sourceFilePath: managedFile.path,
            fileName: meta.fileName,
            fileFormat: meta.fileFormat,
            fileSizeBytes: meta.fileSizeBytes,
            sampleRateHz: meta.sampleRateHz,
            channels: meta.channels,
            durationMs: meta.durationMs,
            recordedAt: meta.recordedAt,
            siteName: _siteController.text.trim().isEmpty
                ? null
                : _siteController.text.trim(),
            latitude: lat,
            longitude: lon,
            isLocationSensitive: _isLocationSensitive,
            notes: _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim(),
          );
      ref.read(appLoggerProvider).info(
            'Imported recording "${meta.fileName}" ($id)',
            scope: 'ImportMetadataDialog',
          );
      if (!mounted) return;
      Navigator.of(context).pop(
        ImportModalResult(
          recordingUuid: id,
          analyzeImmediately: analyzeImmediately,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _inspectionError = e;
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final err = _inspectionError;
    final isTooLarge = err is AudioFileTooLargeException;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.audio_file_outlined),
          SizedBox(width: 8),
          Text('Import Recording & Field Metadata'),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: _isInspecting
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text(
                        'Checking file size (512 MB limit) and audio headers...'),
                  ],
                ),
              )
            : err != null
                ? _buildErrorContent(context, err, isTooLarge)
                : _buildForm(context),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (isTooLarge)
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(
              const ImportModalResult(openAudacityGuide: true),
            ),
            icon: const Icon(Icons.menu_book),
            label: const Text('How to Split Large Files in Audacity'),
          )
        else if (_metadata != null) ...[
          OutlinedButton(
            onPressed:
                _isSaving ? null : () => _save(analyzeImmediately: false),
            child: const Text('Save to Library'),
          ),
          FilledButton.icon(
            onPressed: _isSaving ? null : () => _save(analyzeImmediately: true),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Save & Analyze Now'),
          ),
        ],
      ],
    );
  }

  Widget _buildErrorContent(
    BuildContext context,
    Object err,
    bool isTooLarge,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isTooLarge ? const Color(0xFFFFFBEB) : const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isTooLarge ? const Color(0xFFF59E0B) : const Color(0xFFEF4444),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isTooLarge
                ? 'File Exceeds 512 MB v1.0 Limit'
                : 'Could Not Import Audio File',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Text(err.toString()),
          if (isTooLarge) ...[
            const SizedBox(height: 10),
            const Text(
              'Tip: Use the free Audacity desktop editor to split multi-hour '
              'recordings into ~60-minute WAV chunks (under 512 MB each).',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final meta = _metadata!;
    final sizeMb = (meta.fileSizeBytes / (1024 * 1024)).toStringAsFixed(2);
    final durSec = meta.durationMs != null
        ? (meta.durationMs! / 1000.0).toStringAsFixed(1)
        : 'Unknown';

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${meta.fileName} • ${meta.fileFormat.toUpperCase()} • '
                '$sizeMb MB • ${meta.sampleRateHz ?? "?"} Hz • ${durSec}s\n'
                'Copied into your local Froggy Calls library so it remains available even if the original file is moved or deleted.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Recording Title *',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Title is required.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _siteController,
              decoration: const InputDecoration(
                labelText: 'Wetland / Study Site Name',
                hintText: 'e.g., North Vernal Pool #4',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _latController,
                    decoration: const InputDecoration(
                      labelText: 'Latitude (Optional)',
                      hintText: 'e.g., 33.9137',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _lonController,
                    decoration: const InputDecoration(
                      labelText: 'Longitude (Optional)',
                      hintText: 'e.g., -98.4934',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isLocationSensitive,
              onChanged: (v) => setState(() => _isLocationSensitive = v),
              title: const Text('Location-Sensitive Habitat (Protect GPS)'),
              subtitle: const Text(
                'Recommended default: redacts exact coordinates during exports.',
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Habitat & Recorder Notes',
                hintText: 'AudioMoth, rain/wind conditions, chorus density...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
