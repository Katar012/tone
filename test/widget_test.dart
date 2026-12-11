import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tone/app/app.dart';
import 'package:tone/bootstrap/providers.dart';

import 'package:drift/native.dart';
import 'package:tone/core/database/tone_database.dart';

void main() {
  testWidgets('opens dark and switches among exactly three destinations', (
    tester,
  ) async {
    final db = ToneDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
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
    await tester.tap(find.text('Routine').last);
    await tester.pump();
    expect(find.text('Routine'), findsNWidgets(2));
    await tester.tap(find.text('Exercises').last);
    await tester.pump();
    expect(find.text('Exercises'), findsNWidgets(2));
    await tester.tap(find.byTooltip('More options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Progress'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Settings'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
