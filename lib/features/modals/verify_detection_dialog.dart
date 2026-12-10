// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../data/audio_engine/audio_playback_controller.dart';
import '../../data/database/app_database.dart';
import 'species_editor_dialog.dart';

/// Modal B: Verify, Re-Label, or Save Manual Frog Call (`FR-07`, `UC-04`).
class VerifyDetectionDialog extends ConsumerStatefulWidget {
  const VerifyDetectionDialog({
    super.key,
    required this.detection,
    required this.recording,
    required this.speciesCatalog,
    this.clippedExemplarRelPath,
    this.isNewlyCreatedManual = false,
  });

  final Detection detection;
  final AudioRecording recording;
  final List<SpeciesProfile> speciesCatalog;
  final String? clippedExemplarRelPath;
  final bool isNewlyCreatedManual;

  @override
  ConsumerState<VerifyDetectionDialog> createState() =>
      _VerifyDetectionDialogState();
}

class _VerifyDetectionDialogState extends ConsumerState<VerifyDetectionDialog> {
  late String _status;
  String? _selectedSpeciesUuid;
  late final TextEditingController _notesController;
  late final TextEditingController _sampleLabelController;
  bool _saveToSpeciesLibrary = true;
  bool _setAsFeaturedSnippet = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.isNewlyCreatedManual
        ? 'confirmed'
        : widget.detection.labelStatus;
    _selectedSpeciesUuid = widget.detection.speciesUuid;
    _notesController = TextEditingController(
      text: widget.detection.reviewerNotes ?? '',
    );
    final startLabel = (widget.detection.startMs / 1000.0).toStringAsFixed(3);
    final endLabel = (widget.detection.endMs / 1000.0).toStringAsFixed(3);
    _sampleLabelController = TextEditingController(
      text: '${widget.recording.title} (${startLabel}s – ${endLabel}s)',
    );
    _saveToSpeciesLibrary = widget.clippedExemplarRelPath != null &&
        (widget.isNewlyCreatedManual || _status == 'confirmed');
  }

  @override
  void dispose() {
    _notesController.dispose();
    _sampleLabelController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final isUnknown = _status == 'unknown_frog' ||
        (_status != 'rejected' && _selectedSpeciesUuid == null);
    final effectiveStatus =
        (_status == 'confirmed' && _selectedSpeciesUuid == null)
            ? 'unknown_frog'
            : _status;

    await ref.read(recordingRepositoryProvider).updateDetectionLabel(
          detectionUuid: widget.detection.detectionUuid,
          labelStatus: effectiveStatus,
          speciesUuid: isUnknown ? null : _selectedSpeciesUuid,
          clearSpeciesUuid: isUnknown,
          reviewerNotes: _notesController.text.trim(),
        );

    // If rejected or unmarked as a known species, remove linked audio samples.
    if (effectiveStatus == 'rejected' || isUnknown) {
      await ref
          .read(speciesRepositoryProvider)
          .deleteAudioSamplesByDetection(widget.detection.detectionUuid);
    }

    // Optionally add the clipped call directly into the frog's Audio Library.
    final clipPath = widget.clippedExemplarRelPath;
    if (_saveToSpeciesLibrary &&
        clipPath != null &&
        clipPath.isNotEmpty &&
        !isUnknown &&
        effectiveStatus != 'rejected' &&
        _selectedSpeciesUuid != null) {
      final label = _sampleLabelController.text.trim().isEmpty
          ? widget.recording.title
          : _sampleLabelController.text.trim();
      await ref.read(speciesRepositoryProvider).addAudioSample(
            speciesUuid: _selectedSpeciesUuid!,
            audioRelPath: clipPath,
            label: label,
            sourceRecordingUuid: widget.recording.recordingUuid,
            sourceDetectionUuid: widget.detection.detectionUuid,
            startMs: widget.detection.startMs,
            endMs: widget.detection.endMs,
            durationMs:
                (widget.detection.endMs - widget.detection.startMs).clamp(
              0,
              1 << 30,
            ),
            minFreqHz: widget.detection.minFreqHz,
            maxFreqHz: widget.detection.maxFreqHz,
            isFeatured: _setAsFeaturedSnippet,
            notes: _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim(),
          );
    }

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _deleteDetection() async {
    setState(() => _isSaving = true);
    await ref
        .read(speciesRepositoryProvider)
        .deleteAudioSamplesByDetection(widget.detection.detectionUuid);
    await ref
        .read(recordingRepositoryProvider)
        .deleteDetection(widget.detection.detectionUuid);
    if (!mounted) return;
    Navigator.of(context).pop(false);
  }

  Future<void> _promoteToNewSpecies() async {
    final createdUuid = await showDialog<String>(
      context: context,
      builder: (ctx) => SpeciesEditorDialog(
        promoteFromDetection: widget.detection,
        prefilledAudioRelPath: widget.clippedExemplarRelPath,
      ),
    );
    if (createdUuid != null && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final startSec = (widget.detection.startMs / 1000.0).toStringAsFixed(3);
    final endSec = (widget.detection.endMs / 1000.0).toStringAsFixed(3);
    final durMs = widget.detection.endMs - widget.detection.startMs;
    final confPct = widget.detection.confidence != null
        ? '${(widget.detection.confidence! * 100).round()}%'
        : 'Manual';
    final canSaveClip = widget.clippedExemplarRelPath != null &&
        _status != 'unknown_frog' &&
        _status != 'rejected' &&
        _selectedSpeciesUuid != null;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.verified_outlined),
          const SizedBox(width: 8),
          Text(
            widget.isNewlyCreatedManual
                ? 'Label Selected Frog Call'
                : 'Verify or Re-Label Frog Call',
          ),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Segment: ${startSec}s – ${endSec}s ($durMs ms) • $confPct',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        if (widget.detection.minFreqHz != null &&
                            widget.detection.maxFreqHz != null)
                          Text(
                            'Frequency Band: '
                            '${widget.detection.minFreqHz!.round()}–'
                            '${widget.detection.maxFreqHz!.round()} Hz',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        ref.read(audioPlaybackProvider.notifier).playSegment(
                              Duration(milliseconds: widget.detection.startMs),
                              Duration(milliseconds: widget.detection.endMs),
                            ),
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: const Text('Play'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(
                  labelText: 'Verification Status',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'confirmed',
                    child: Text('Confirmed (Verified Call)'),
                  ),
                  DropdownMenuItem(
                    value: 'suggested',
                    child: Text('Suggested (Needs Review)'),
                  ),
                  DropdownMenuItem(
                    value: 'unknown_frog',
                    child: Text('Unknown Frog (UNKNOWN_FROG)'),
                  ),
                  DropdownMenuItem(
                    value: 'rejected',
                    child: Text('Rejected (False Positive / Noise)'),
                  ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  setState(() => _status = val);
                },
              ),
              const SizedBox(height: 12),
              if (_status != 'unknown_frog' && _status != 'rejected') ...[
                DropdownButtonFormField<String?>(
                  initialValue: widget.speciesCatalog.any(
                    (s) => s.speciesUuid == _selectedSpeciesUuid,
                  )
                      ? _selectedSpeciesUuid
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Assigned Frog Species',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('-- Select Species --'),
                    ),
                    for (final s in widget.speciesCatalog)
                      DropdownMenuItem<String?>(
                        value: s.speciesUuid,
                        child: Text.rich(
                          TextSpan(
                            text: '${s.commonName} (',
                            children: [
                              TextSpan(
                                text: s.scientificName,
                                style: const TextStyle(
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                              const TextSpan(text: ')'),
                            ],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (val) =>
                      setState(() => _selectedSpeciesUuid = val),
                ),
                const SizedBox(height: 12),
              ],
              if (canSaveClip) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _saveToSpeciesLibrary,
                        onChanged: (v) =>
                            setState(() => _saveToSpeciesLibrary = v ?? false),
                        title: const Text(
                          'Add clipped call to this frog\'s Audio Library',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (_saveToSpeciesLibrary) ...[
                        TextField(
                          controller: _sampleLabelController,
                          decoration: const InputDecoration(
                            labelText: 'Audio Sample Label',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _setAsFeaturedSnippet,
                          onChanged: (v) => setState(
                            () => _setAsFeaturedSnippet = v ?? false,
                          ),
                          title: const Text(
                            'Set as featured playable snippet on species card',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reviewer Field Notes',
                  hintText:
                      'e.g., Faint chorus in background, distinct trill...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome, color: Color(0xFFD97706)),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Recognize a frog not yet in your local catalog?',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: _isSaving ? null : _promoteToNewSpecies,
                      child: const Text('Promote to New Species'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Click outside this window to cancel without saving changes.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (!widget.isNewlyCreatedManual)
          TextButton.icon(
            onPressed: _isSaving ? null : _deleteDetection,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Delete'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
          ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: const Text('Save Verification'),
        ),
      ],
    );
  }
}
