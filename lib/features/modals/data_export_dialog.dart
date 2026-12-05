import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../data/database/app_database.dart';
import '../../data/export/data_export_service.dart';

/// Modal C: Data Export Modal (CSV / JSON for Excel, R, Python, GIS; `FR-11`).
class DataExportDialog extends ConsumerStatefulWidget {
  const DataExportDialog({
    super.key,
    this.currentRecording,
  });

  final AudioRecording? currentRecording;

  @override
  ConsumerState<DataExportDialog> createState() => _DataExportDialogState();
}

class _DataExportDialogState extends ConsumerState<DataExportDialog> {
  late bool _currentRecordingOnly;
  bool _verifiedOnly = true;
  bool _redactSensitiveCoordinates = true;
  ExportFormat _format = ExportFormat.csv;
  bool _isExporting = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _currentRecordingOnly = widget.currentRecording != null;
  }

  Future<void> _export() async {
    final ext = _format == ExportFormat.csv ? 'csv' : 'json';
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Froggy Calls Detections',
      fileName: 'froggy_calls_detections.$ext',
      allowedExtensions: [ext],
      type: FileType.custom,
    );
    if (path == null) return;

    setState(() {
      _isExporting = true;
      _statusMessage = null;
    });

    try {
      final recRepo = ref.read(recordingRepositoryProvider);
      final speciesList =
          await ref.read(speciesRepositoryProvider).getSpeciesList(
                includeArchived: true,
              );
      final speciesById = {for (final s in speciesList) s.speciesUuid: s};

      final List<AudioRecording> recordings;
      if (_currentRecordingOnly && widget.currentRecording != null) {
        recordings = [widget.currentRecording!];
      } else {
        recordings = await recRepo.watchLibrary().first;
      }
      final recById = {for (final r in recordings) r.recordingUuid: r};

      final detections =
          _currentRecordingOnly && widget.currentRecording != null
              ? await recRepo.getDetectionsForRecording(
                  widget.currentRecording!.recordingUuid,
                )
              : await recRepo.getAllDetections();

      final exportRows = <DetectionExportRow>[];
      for (final d in detections) {
        if (_verifiedOnly && d.labelStatus != 'confirmed') continue;
        final rec = recById[d.recordingUuid];
        if (rec == null) continue;
        exportRows.add(
          DetectionExportRow(
            detection: d,
            recording: rec,
            species: d.speciesUuid != null ? speciesById[d.speciesUuid] : null,
          ),
        );
      }

      await const DataExportService().exportDetections(
        destinationFile: File(path),
        rows: exportRows,
        format: _format,
        redactSensitiveCoordinates: _redactSensitiveCoordinates,
      );

      if (!mounted) return;
      Navigator.of(context).pop(path);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _statusMessage = 'Export failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.download_outlined),
          SizedBox(width: 8),
          Text('Export Research Data'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.currentRecording != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _currentRecordingOnly,
                onChanged: (v) => setState(() => _currentRecordingOnly = v),
                title: const Text('Current Recording Only'),
                subtitle: Text(widget.currentRecording!.title),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _verifiedOnly,
              onChanged: (v) => setState(() => _verifiedOnly = v),
              title: const Text('Verified Detections Only'),
              subtitle: const Text(
                'Turn off to include Suggested and UNKNOWN_FROG calls.',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _redactSensitiveCoordinates,
              onChanged: (v) => setState(() => _redactSensitiveCoordinates = v),
              title: const Text('Protect Sensitive Habitat GPS'),
              subtitle: const Text(
                'Omits lat/lon on recordings marked Location-Sensitive.',
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<ExportFormat>(
              segments: const [
                ButtonSegment(
                  value: ExportFormat.csv,
                  label: Text('CSV (Excel / R / GIS)'),
                  icon: Icon(Icons.table_chart_outlined),
                ),
                ButtonSegment(
                  value: ExportFormat.json,
                  label: Text('JSON (Python)'),
                  icon: Icon(Icons.data_object),
                ),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _statusMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _isExporting ? null : _export,
          icon: const Icon(Icons.save_alt),
          label: Text(
              _isExporting ? 'Exporting...' : 'Choose Destination & Export'),
        ),
      ],
    );
  }
}
