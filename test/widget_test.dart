import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tone/app/app.dart';

void main() {
  testWidgets('opens dark and switches among exactly three destinations', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: ToneApp()));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(AppBar))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.text('Workout').last);
    await tester.pumpAndSettle();
    expect(find.text('Workout'), findsNWidgets(2));
    await tester.tap(find.text('Progress').last);
    await tester.pumpAndSettle();
    expect(find.text('Progress'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Licenses'), findsOneWidget);
  });
}
