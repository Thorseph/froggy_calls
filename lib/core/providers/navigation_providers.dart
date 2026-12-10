import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Top-level navigation destinations matching `04_navigation_diagram.md`.
enum AppNavTab {
  library,
  workspace,
  speciesGuide,
  settings,
  userGuide,
}

final selectedNavTabProvider = StateProvider<AppNavTab>(
  (ref) => AppNavTab.library,
);

final activeRecordingUuidProvider = StateProvider<String?>((ref) => null);

/// Optional detection UUID to highlight (without auto-playing) when jumping
/// from the Library screen into the Analysis Workspace.
final pendingSelectedDetectionUuidProvider =
    StateProvider<String?>((ref) => null);

final selectedSpeciesUuidProvider = StateProvider<String?>((ref) => null);

final selectedUserGuideSlugProvider = StateProvider<String>(
  (ref) => '00_QUICKSTART',
);
