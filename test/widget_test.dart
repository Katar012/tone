import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tone/app/app.dart';
import 'package:tone/bootstrap/providers.dart';

import 'program_and_storage_test.dart' show openDb;

void main() {
  testWidgets('opens dark and switches among exactly three destinations', (
    tester,
  ) async {
    final db = (await tester.runAsync(openDb))!;
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        programReadyProvider.overrideWith((ref) async {}),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ToneApp()),
    );
    await tester.pump();
    expect(
      Theme.of(tester.element(find.byType(AppBar))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.text('Workout').last);
    await tester.pump();
    expect(find.text('Workout'), findsNWidgets(2));
    await tester.tap(find.text('Progress').last);
    await tester.pump();
    expect(find.text('Progress'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Settings').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Settings'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
