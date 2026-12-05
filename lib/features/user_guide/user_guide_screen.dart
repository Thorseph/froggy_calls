import 'dart:io';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/navigation_providers.dart';

class UserGuideTopic {
  const UserGuideTopic({
    required this.slug,
    required this.title,
    required this.subtitle,
    required this.assetPath,
  });

  final String slug;
  final String title;
  final String subtitle;
  final String assetPath;
}

const List<UserGuideTopic> kUserGuideTopics = [
  UserGuideTopic(
    slug: '00_QUICKSTART',
    title: '0. Quickstart Guide',
    subtitle: 'Installing Froggy Calls & analyzing your first recording',
    assetPath: 'docs/user_guide/00_QUICKSTART.md',
  ),
  UserGuideTopic(
    slug: '01_AUDIO_PREP',
    title: '1. Audio Prep & Audacity Splitting',
    subtitle: '512 MB file limit & step-by-step Audacity splitting tutorial',
    assetPath: 'docs/user_guide/01_AUDIO_PREP.md',
  ),
  UserGuideTopic(
    slug: '02_REVIEWING_CALLS',
    title: '2. Reviewing Spectrograms & Calls',
    subtitle: 'Known vs. Unknown highlights, Segment Jump List, & verification',
    assetPath: 'docs/user_guide/02_REVIEWING_CALLS.md',
  ),
  UserGuideTopic(
    slug: '03_EXPORTING_DATA',
    title: '3. Exporting Data (Excel / R / GIS)',
    subtitle: 'CSV & JSON exports with GPS privacy protection',
    assetPath: 'docs/user_guide/03_EXPORTING_DATA.md',
  ),
  UserGuideTopic(
    slug: '04_FAQ_AND_BACKUPS',
    title: '4. Workspace Backups & Troubleshooting',
    subtitle: 'One-click .zip backups, diagnostic logs, & common questions',
    assetPath: 'docs/user_guide/04_FAQ_AND_BACKUPS.md',
  ),
  UserGuideTopic(
    slug: '05_MANAGING_SPECIES_CATALOG',
    title: '5. Managing the Frog Species Catalog',
    subtitle: 'Creating frog cards, promoting unknowns, & .frogpack.zip / CSV',
    assetPath: 'docs/user_guide/05_MANAGING_SPECIES_CATALOG.md',
  ),
];

/// Screen 5: Offline In-App Biologist User Guide (`FR-12`, `UC-06`).
class UserGuideScreen extends ConsumerWidget {
  const UserGuideScreen({super.key});

  Future<String> _loadGuideContent(UserGuideTopic topic) async {
    try {
      return await rootBundle.loadString(topic.assetPath);
    } catch (_) {
      return '# ${topic.title}\n\nGuide file `${topic.assetPath}` is available '
          'in the repository under `docs/user_guide/`.';
    }
  }

  Future<void> _saveAllGuidesCopy(BuildContext context) async {
    final destPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Offline Biologist User Guide (.md)',
      fileName: 'Froggy_Calls_User_Guide.md',
      type: FileType.custom,
      allowedExtensions: ['md'],
    );
    if (destPath == null) return;

    final buffer = StringBuffer();
    for (final topic in kUserGuideTopics) {
      buffer.writeln(await _loadGuideContent(topic));
      buffer.writeln('\n---\n');
    }
    await File(destPath).writeAsString(buffer.toString(), flush: true);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved offline User Guide to $destPath')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeSlug = ref.watch(selectedUserGuideSlugProvider);
    final topic =
        kUserGuideTopics.where((t) => t.slug == activeSlug).firstOrNull ??
            kUserGuideTopics.first;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'In-App Biologist User Guide',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text(
                    '100% offline plain-language documentation for field biologists',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: () => _saveAllGuidesCopy(context),
                icon: const Icon(Icons.save_alt),
                label: const Text('Save Offline Guide Copy'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 280,
                  child: ListView.separated(
                    itemCount: kUserGuideTopics.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final item = kUserGuideTopics[index];
                      final isSelected = item.slug == topic.slug;
                      return ListTile(
                        selected: isSelected,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        title: Text(
                          item.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          item.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => ref
                            .read(selectedUserGuideSlugProvider.notifier)
                            .state = item.slug,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: FutureBuilder<String>(
                      future: _loadGuideContent(topic),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: SelectableText(
                            snapshot.data!,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(height: 1.55),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
