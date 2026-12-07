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
                          child: _MarkdownGuideView(markdown: snapshot.data!),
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

class _MarkdownGuideView extends StatelessWidget {
  const _MarkdownGuideView({required this.markdown});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = markdown.split('\n');
    final widgets = <Widget>[];

    for (final rawLine in lines) {
      final line = rawLine.trimRight();
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }
      if (trimmed == '---') {
        widgets.add(const Divider(height: 20));
        continue;
      }
      if (trimmed.startsWith('# ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              trimmed.substring(2),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF14532D),
              ),
            ),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('## ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(
              trimmed.substring(3),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('> ')) {
        widgets.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(8),
              border: Border(
                left: BorderSide(color: theme.colorScheme.primary, width: 4),
              ),
            ),
            child: _richInlineText(context, trimmed.substring(2)),
          ),
        );
        continue;
      }
      if (trimmed.startsWith('* ') || trimmed.startsWith('- ')) {
        final indent = line.startsWith('  ') ? 28.0 : 12.0;
        widgets.add(
          Padding(
            padding: EdgeInsets.only(left: indent, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  ',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                Expanded(child: _richInlineText(context, trimmed.substring(2))),
              ],
            ),
          ),
        );
        continue;
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _richInlineText(context, trimmed),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _richInlineText(BuildContext context, String text) {
    final baseStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          height: 1.5,
        );
    final spans = <InlineSpan>[];
    final tokenPattern = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
    var cursor = 0;

    for (final match in tokenPattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: match.group(1)!.replaceAll('`', ''),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.primary,
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
    );
  }
}
