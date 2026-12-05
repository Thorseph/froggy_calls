import 'dart:typed_data';

import '../repositories/species_repository.dart';

class SpeciesPackManifest {
  const SpeciesPackManifest({
    required this.specVersion,
    required this.packId,
    required this.name,
    this.description,
    this.regionCodes = const [],
    required this.author,
    this.institution,
    required this.license,
    required this.createdAt,
    this.speciesCount,
  });

  final String specVersion;
  final String packId;
  final String name;
  final String? description;
  final List<String> regionCodes;
  final String author;
  final String? institution;
  final String license;
  final String createdAt;
  final int? speciesCount;

  Map<String, dynamic> toJson() => {
        'spec_version': specVersion,
        'pack_id': packId,
        'name': name,
        if (description != null) 'description': description,
        if (regionCodes.isNotEmpty) 'region_codes': regionCodes,
        'author': author,
        if (institution != null) 'institution': institution,
        'license': license,
        'created_at': createdAt,
        if (speciesCount != null) 'species_count': speciesCount,
      };

  factory SpeciesPackManifest.fromJson(Map<String, dynamic> json) {
    final specVersion = (json['spec_version'] as String?)?.trim() ?? '';
    final packId = (json['pack_id'] as String?)?.trim() ?? '';
    final name = (json['name'] as String?)?.trim() ?? '';
    final author = (json['author'] as String?)?.trim() ?? 'Unknown Author';
    final license = (json['license'] as String?)?.trim() ?? 'CC-BY-4.0';
    final createdAt = (json['created_at'] as String?)?.trim() ??
        DateTime.now().toUtc().toIso8601String();
    final regionsRaw = json['region_codes'];
    final regions = regionsRaw is List
        ? regionsRaw
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    return SpeciesPackManifest(
      specVersion: specVersion,
      packId: packId,
      name: name,
      description: (json['description'] as String?)?.trim(),
      regionCodes: regions,
      author: author,
      institution: (json['institution'] as String?)?.trim(),
      license: license,
      createdAt: createdAt,
      speciesCount: (json['species_count'] as num?)?.toInt(),
    );
  }
}

class SpeciesPackEntry {
  const SpeciesPackEntry({
    this.speciesUuid,
    required this.scientificName,
    this.commonNames = const [],
    this.family,
    this.gbifTaxonKey,
    this.amphibiaWebId,
    this.lowFreqHz,
    this.highFreqHz,
    this.callDescription,
    this.regions = const [],
    this.habitatNotes,
    this.primaryPhotoPath,
    this.referenceAudioPath,
    this.provenanceSource,
    this.provenanceAuthor,
    this.license = 'CC-BY-4.0',
  });

  final String? speciesUuid;
  final String scientificName;
  final List<String> commonNames;
  final String? family;
  final int? gbifTaxonKey;
  final String? amphibiaWebId;
  final double? lowFreqHz;
  final double? highFreqHz;
  final String? callDescription;
  final List<String> regions;
  final String? habitatNotes;
  final String? primaryPhotoPath;
  final String? referenceAudioPath;
  final String? provenanceSource;
  final String? provenanceAuthor;
  final String license;

  String get primaryCommonName =>
      commonNames.isNotEmpty ? commonNames.first : scientificName;
}

class SpeciesPackWarning {
  const SpeciesPackWarning({
    required this.message,
    this.rowNumber,
    this.isFatalRow = false,
  });

  final int? rowNumber;
  final String message;
  final bool isFatalRow;

  @override
  String toString() => rowNumber != null ? 'Row $rowNumber: $message' : message;
}

class SpeciesPackImportPreview {
  const SpeciesPackImportPreview({
    required this.sourceFormat,
    required this.manifest,
    required this.entries,
    required this.newCount,
    required this.existingMatchCount,
    required this.archivedMatchCount,
    required this.warnings,
    required this.mediaBytesByArchivePath,
  });

  /// `frogpack_zip` or `csv`.
  final String sourceFormat;
  final SpeciesPackManifest manifest;
  final List<SpeciesPackEntry> entries;
  final int newCount;
  final int existingMatchCount;
  final int archivedMatchCount;
  final List<SpeciesPackWarning> warnings;
  final Map<String, Uint8List> mediaBytesByArchivePath;

  String get summaryLine =>
      '$newCount new species, $existingMatchCount existing matches, '
      '${warnings.length} warning(s)';
}

class SpeciesPackImportResult {
  const SpeciesPackImportResult({
    required this.insertedCount,
    required this.updatedCount,
    required this.skippedCount,
    required this.warnings,
  });

  final int insertedCount;
  final int updatedCount;
  final int skippedCount;
  final List<SpeciesPackWarning> warnings;
}

class SpeciesPackFormatException implements Exception {
  const SpeciesPackFormatException(this.message);

  final String message;

  @override
  String toString() => 'SpeciesPackFormatException: $message';
}

/// Strategy requested when importing over an archived local species.
enum ArchivedSpeciesHandling {
  keepArchived,
  unarchive,
}

extension SpeciesMergeStrategyUi on SpeciesMergeStrategy {
  String get label => switch (this) {
        SpeciesMergeStrategy.skipExisting => 'Skip Existing (Safest)',
        SpeciesMergeStrategy.updateEmptyOnly => 'Update Empty Fields Only',
        SpeciesMergeStrategy.overwrite => 'Overwrite Existing',
      };
}
