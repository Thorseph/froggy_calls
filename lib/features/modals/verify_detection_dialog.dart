// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../data/database/app_database.dart';
import 'species_editor_dialog.dart';

/// Modal B: Verify & Re-Label Call Modal (`FR-07`, `UC-04`, `Promote-from-Unknown`).
class VerifyDetectionDialog extends ConsumerStatefulWidget {
  const VerifyDetectionDialog({
    super.key,
    required this.detection,
    required this.recording,
    required this.speciesCatalog,
    this.clippedExemplarRelPath,
  });

  final Detection detection;
  final AudioRecording recording;
  final List<SpeciesProfile> speciesCatalog;
  final String? clippedExemplarRelPath;

  @override
  ConsumerState<VerifyDetectionDialog> createState() =>
      _VerifyDetectionDialogState();
}

class _VerifyDetectionDialogState extends ConsumerState<VerifyDetectionDialog> {
  late String _status;
  String? _selectedSpeciesUuid;
  late final TextEditingController _notesController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.detection.labelStatus;
    _selectedSpeciesUuid = widget.detection.speciesUuid;
    _notesController = TextEditingController(
      text: widget.detection.reviewerNotes ?? '',
    );
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final isUnknown = _status == 'unknown_frog';
    await ref.read(recordingRepositoryProvider).updateDetectionLabel(
          detectionUuid: widget.detection.detectionUuid,
          labelStatus: _status,
          speciesUuid: isUnknown ? null : _selectedSpeciesUuid,
          clearSpeciesUuid: isUnknown,
          reviewerNotes: _notesController.text.trim(),
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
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
    final startSec = (widget.detection.startMs / 1000.0).toStringAsFixed(2);
    final endSec = (widget.detection.endMs / 1000.0).toStringAsFixed(2);
    final confPct = widget.detection.confidence != null
        ? '${(widget.detection.confidence! * 100).round()}%'
        : 'Manual';

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.verified_outlined),
          SizedBox(width: 8),
          Text('Verify or Re-Label Frog Call'),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Segment: ${startSec}s – ${endSec}s • Confidence: $confPct',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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
                        child: Text('${s.commonName} (${s.scientificName})'),
                      ),
                  ],
                  onChanged: (val) =>
                      setState(() => _selectedSpeciesUuid = val),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _notesController,
                maxLines: 3,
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
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: const Text('Save Verification'),
        ),
      ],
    );
  }
}
