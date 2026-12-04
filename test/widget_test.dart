import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:froggy_calls/main.dart';

void main() {
  testWidgets('Desktop shell renders status badges and navigates all 5 screens',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: FroggyCallsApp()));

    // Verify top status bar badges.
    expect(find.text('Froggy Calls'), findsOneWidget);
    expect(find.text('Mock Engine v0.1'), findsOneWidget);
    expect(find.text('Offline Mode'), findsOneWidget);

    // Default screen is Library & Recordings Dashboard.
    expect(find.text('Library & Recordings Dashboard'), findsOneWidget);

    // Navigate to Analysis Workspace.
    await tester.tap(find.text('Workspace'));
    await tester.pumpAndSettle();
    expect(find.text('Analysis Workspace'), findsOneWidget);

    // Navigate to Species Guide.
    await tester.tap(find.text('Species'));
    await tester.pumpAndSettle();
    expect(find.text('Species Guide & Editable Catalog'), findsOneWidget);

    // Navigate to Settings.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings & Engine Configuration'), findsOneWidget);

    // Navigate to Biologist User Guide.
    await tester.tap(find.text('User Guide'));
    await tester.pumpAndSettle();
    expect(find.text('In-App Biologist User Guide'), findsOneWidget);
  });
}
