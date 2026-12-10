import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/providers/app_providers.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/species_repository.dart';

/// Modal D: Species Profile Editor (`FR-14`, `UC-07`).
/// Supports creating a new species, editing/archiving an existing species, or
/// Promote-from-Unknown directly from Modal B.
class SpeciesEditorDialog extends ConsumerStatefulWidget {
  const SpeciesEditorDialog({
    super.key,
    this.existingSpecies,
    this.promoteFromDetection,
    this.prefilledAudioRelPath,
    this.prefilledScientificName,
  });

  final SpeciesProfile? existingSpecies;
  final Detection? promoteFromDetection;
  final String? prefilledAudioRelPath;
  final String? prefilledScientificName;

  @override
  ConsumerState<SpeciesEditorDialog> createState() =>
      _SpeciesEditorDialogState();
}

class _SpeciesEditorDialogState extends ConsumerState<SpeciesEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _commonController;
  late final TextEditingController _sciController;
  late final TextEditingController _familyController;
  late final TextEditingController _gbifController;
  late final TextEditingController _awController;
  late final TextEditingController _minFreqController;
  late final TextEditingController _maxFreqController;
  late final TextEditingController _callDescController;
  late final TextEditingController _habitatController;
  late final TextEditingController _licenseController;

  late String _targetUuid;
  String? _photoRelPath;
  String? _audioRelPath;
  bool _isSaving = false;
  String? _warningMessage;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingSpecies;
    final det = widget.promoteFromDetection;

    _targetUuid = existing?.speciesUuid ?? const Uuid().v4();
    _photoRelPath = existing?.referencePhotoRelPath;
    _audioRelPath =
        existing?.referenceAudioRelPath ?? widget.prefilledAudioRelPath;

    _commonController = TextEditingController(
      text: existing?.commonName ?? '',
    );
    _sciController = TextEditingController(
      text: existing?.scientificName ?? widget.prefilledScientificName ?? '',
    );
    _familyController = TextEditingController(
      text: existing?.taxonomicFamily ?? '',
    );
    _gbifController = TextEditingController(
      text: existing?.gbifTaxonKey?.toString() ?? '',
    );
    _awController = TextEditingController(
      text: existing?.amphibiaWebId ?? '',
    );
    _minFreqController = TextEditingController(
      text: (existing?.minFreqHz ?? det?.minFreqHz)?.round().toString() ?? '',
    );
    _maxFreqController = TextEditingController(
      text: (existing?.maxFreqHz ?? det?.maxFreqHz)?.round().toString() ?? '',
    );
    _callDescController = TextEditingController(
      text: existing?.callDescription ?? det?.reviewerNotes ?? '',
    );
    _habitatController = TextEditingController(
      text: existing?.habitatAndRegionNotes ?? '',
    );
    _licenseController = TextEditingController(
      text: existing?.license ?? 'CC-BY-4.0',
    );
  }

  @override
  void dispose() {
    _commonController.dispose();
    _sciController.dispose();
    _familyController.dispose();
    _gbifController.dispose();
    _awController.dispose();
    _minFreqController.dispose();
    _maxFreqController.dispose();
    _callDescController.dispose();
    _habitatController.dispose();
    _licenseController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
    );
    final path = res?.files.single.path;
    if (path == null) return;
    try {
      final rel = await ref
          .read(mediaStoreProvider)
          .importPhotoFile(File(path), speciesUuid: _targetUuid);
      if (!mounted) return;
      setState(() {
        _photoRelPath = rel;
        _warningMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _warningMessage = e.toString());
    }
  }

  Future<void> _pickAudio() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['wav', 'mp3', 'flac', 'ogg'],
    );
    final path = res?.files.single.path;
    if (path == null) return;
    try {
      final rel = await ref
          .read(mediaStoreProvider)
          .importReferenceAudioFile(File(path), speciesUuid: _targetUuid);
      if (!mounted) return;
      setState(() {
        _audioRelPath = rel;
        _warningMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _warningMessage = e.toString());
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _warningMessage = null;
    });

    final repo = ref.read(speciesRepositoryProvider);
    final sciName = _sciController.text.trim();
    final minHz = _minFreqController.text.trim().isEmpty
        ? null
        : double.tryParse(_minFreqController.text.trim());
    final maxHz = _maxFreqController.text.trim().isEmpty
        ? null
        : double.tryParse(_maxFreqController.text.trim());
    final gbif = _gbifController.text.trim().isEmpty
        ? null
        : int.tryParse(_gbifController.text.trim());

    try {
      // Check duplicate scientific name when creating a new species (`UC-07 A1`).
      if (widget.existingSpecies == null) {
        final duplicate = await repo.findMatch(scientificName: sciName);
        if (duplicate != null) {
          if (!mounted) return;
          setState(() {
            _isSaving = false;
            _warningMessage =
                'A species profile for "${duplicate.scientificName}" '
                '(${duplicate.commonName}) already exists. Edit the existing '
                'profile instead of creating a duplicate.';
          });
          return;
        }
      }

      if (widget.promoteFromDetection != null) {
        final newId = await repo.promoteDetectionToSpecies(
          detectionUuid: widget.promoteFromDetection!.detectionUuid,
          commonName: _commonController.text.trim(),
          scientificName: sciName,
          taxonomicFamily: _nullIfEmpty(_familyController.text),
          callDescription: _nullIfEmpty(_callDescController.text),
          habitatAndRegionNotes: _nullIfEmpty(_habitatController.text),
          referencePhotoRelPath: _photoRelPath,
          referenceAudioRelPath: _audioRelPath,
          overrideMinFreqHz: minHz,
          overrideMaxFreqHz: maxHz,
        );
        if (!mounted) return;
        Navigator.of(context).pop(newId);
        return;
      }

      if (widget.existingSpecies != null) {
        await repo.updateSpecies(
          speciesUuid: widget.existingSpecies!.speciesUuid,
          commonName: _commonController.text.trim(),
          scientificName: sciName,
          taxonomicFamily: _nullIfEmpty(_familyController.text),
          gbifTaxonKey: gbif,
          amphibiaWebId: _nullIfEmpty(_awController.text),
          minFreqHz: minHz,
          maxFreqHz: maxHz,
          callDescription: _nullIfEmpty(_callDescController.text),
          habitatAndRegionNotes: _nullIfEmpty(_habitatController.text),
          license: _licenseController.text.trim().isEmpty
              ? 'CC-BY-4.0'
              : _licenseController.text.trim(),
          referencePhotoRelPath: _photoRelPath,
          referenceAudioRelPath: _audioRelPath,
        );
        if (!mounted) return;
        Navigator.of(context).pop(widget.existingSpecies!.speciesUuid);
        return;
      }

      final createdId = await repo.createSpecies(
        speciesUuid: _targetUuid,
        commonName: _commonController.text.trim(),
        scientificName: sciName,
        taxonomicFamily: _nullIfEmpty(_familyController.text),
        gbifTaxonKey: gbif,
        amphibiaWebId: _nullIfEmpty(_awController.text),
        minFreqHz: minHz,
        maxFreqHz: maxHz,
        callDescription: _nullIfEmpty(_callDescController.text),
        habitatAndRegionNotes: _nullIfEmpty(_habitatController.text),
        provenanceNotes: 'Created locally in Species Profile Editor',
        license: _licenseController.text.trim().isEmpty
            ? 'CC-BY-4.0'
            : _licenseController.text.trim(),
        referencePhotoRelPath: _photoRelPath,
        referenceAudioRelPath: _audioRelPath,
      );
      if (_audioRelPath != null && _audioRelPath!.trim().isNotEmpty) {
        await repo.addAudioSample(
          speciesUuid: createdId,
          audioRelPath: _audioRelPath!.trim(),
          label: 'Exemplar Call',
          minFreqHz: minHz,
          maxFreqHz: maxHz,
          isFeatured: true,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(createdId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _warningMessage = 'Failed to save species profile: $e';
      });
    }
  }

  Future<void> _archiveOrDelete() async {
    final existing = widget.existingSpecies;
    if (existing == null) return;
    setState(() => _isSaving = true);
    final repo = ref.read(speciesRepositoryProvider);
    try {
      await repo.deleteSpeciesIfUnused(existing.speciesUuid);
      if (!mounted) return;
      Navigator.of(context).pop('__deleted__');
    } on SpeciesInUseException {
      await repo.archiveSpecies(existing.speciesUuid);
      if (!mounted) return;
      Navigator.of(context).pop('__archived__');
    }
  }

  String? _nullIfEmpty(String raw) {
    final t = raw.trim();
    return t.isEmpty ? null : t;
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingSpecies != null;
    final isPromoting = widget.promoteFromDetection != null;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.pets_outlined),
          const SizedBox(width: 8),
          Text(
            isPromoting
                ? 'Promote Unknown Call to New Species'
                : (isEditing
                    ? 'Edit Frog Species Profile'
                    : 'New Frog Species Profile'),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_warningMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      border: Border.all(color: const Color(0xFFF59E0B)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_warningMessage!),
                  ),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _commonController,
                        decoration: const InputDecoration(
                          labelText: 'Common Name *',
                          hintText: 'e.g., Gray Treefrog',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Common name is required.'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _sciController,
                        style: const TextStyle(fontStyle: FontStyle.italic),
                        decoration: const InputDecoration(
                          labelText: 'Scientific Name (Binomial) *',
                          hintText: 'e.g., Dryophytes versicolor',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Scientific name is required.'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _familyController,
                        decoration: const InputDecoration(
                          labelText: 'Taxonomic Family',
                          hintText: 'e.g., Hylidae',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _gbifController,
                        decoration: const InputDecoration(
                          labelText: 'GBIF Taxon Key (Optional)',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _awController,
                        decoration: const InputDecoration(
                          labelText: 'AmphibiaWeb ID',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _minFreqController,
                        decoration: const InputDecoration(
                          labelText: 'Low Call Freq (Hz)',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _maxFreqController,
                        decoration: const InputDecoration(
                          labelText: 'High Call Freq (Hz)',
                          border: OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.number,
                        validator: (v) {
                          final lo = double.tryParse(
                            _minFreqController.text.trim(),
                          );
                          final hi = double.tryParse((v ?? '').trim());
                          if (lo != null && hi != null && hi <= lo) {
                            return 'Must be > Low Freq';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _callDescController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Call Acoustic Description',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _habitatController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Habitat & Region Notes',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isSaving ? null : _pickPhoto,
                        icon: const Icon(Icons.image_outlined),
                        label: Text(
                          _photoRelPath != null
                              ? 'Photo Attached ✓'
                              : 'Attach Photo',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isSaving ? null : _pickAudio,
                        icon: const Icon(Icons.audiotrack_outlined),
                        label: Text(
                          _audioRelPath != null
                              ? 'Exemplar Clip Attached ✓'
                              : 'Attach Exemplar Audio',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (isEditing)
          TextButton.icon(
            onPressed: _isSaving ? null : _archiveOrDelete,
            icon: const Icon(Icons.archive_outlined),
            label: const Text('Archive / Retire'),
          ),
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: Text(_isSaving ? 'Saving...' : 'Save Species'),
        ),
      ],
    );
  }
}
