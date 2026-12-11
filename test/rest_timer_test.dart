import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tone/bootstrap/providers.dart';
import 'package:tone/features/settings/data/preferences.dart';
import 'package:tone/features/timer/application/rest_timer.dart';
import 'package:tone/features/timer/data/rest_alerts.dart';

import 'program_and_storage_test.dart' show openDb;

class _TestAlerts extends RestAlerts {
  int scheduled = 0;
  int foregroundCount = 0;
  int cancelled = 0;
  final completed = Completer<void>();

  @override
  Future<bool> schedule(
    DateTime deadline,
    Preferences preferences,
    RestNotice notice,
  ) async {
    scheduled++;
    return false;
  }

  @override
  Future<void> cancel() async {
    cancelled++;
  }

  @override
  Future<void> foreground(Preferences preferences) async {
    foregroundCount++;
    if (!completed.isCompleted) completed.complete();
  }
}

void main() {
  test(
    'configures before start and keeps a running deadline immutable',
    () async {
      final db = await openDb();
      final alerts = _TestAlerts();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          restAlertsProvider.overrideWithValue(alerts),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });
      final timer = container.read(restTimerProvider.notifier);
      const notice = (channel: 'Test', title: 'Done', body: 'Done');
      const day = 'xerces:2026-12-14';
      await timer.configure(day, 1);
      expect(container.read(restTimerProvider).value?.mode, RestStatus.idle);
      expect(alerts.scheduled, 0);
      await timer.start(day, 30, notice);
      expect(container.read(restTimerProvider).value?.mode, RestStatus.running);
      final deadline = container.read(restTimerProvider).value?.deadline;
      await timer.configure(day, 90);
      await timer.start(day, 90, notice);
      await timer.reset();
      expect(container.read(restTimerProvider).value?.deadline, deadline);
      await timer.pause();
      expect(container.read(restTimerProvider).value?.mode, RestStatus.paused);
      await timer.resume(notice);
      expect(alerts.scheduled, 2);
      await alerts.completed.future.timeout(const Duration(seconds: 4));
      expect(
        container.read(restTimerProvider).value?.mode,
        RestStatus.completed,
      );
      expect(alerts.foregroundCount, 1);
      expect(alerts.foregroundCount, 1);
      await timer.reset();
      expect(container.read(restTimerProvider).value?.remainingMs, 1000);
      await timer.skip();
      expect(
        container.read(restTimerProvider).value?.mode,
        RestStatus.cancelled,
      );
    },
  );

  test('a restored timer retains its deadline', () async {
    final db = await openDb();
    addTearDown(db.close);
    ProviderContainer reopen() => ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        restAlertsProvider.overrideWithValue(_TestAlerts()),
      ],
    );
    final first = reopen();
    await first.read(restTimerProvider.notifier).start(
      'xerces:2026-12-14',
      120,
      (channel: 'Test', title: 'Done', body: 'Done'),
    );
    final deadline = first.read(restTimerProvider).value!.deadline;
    first.dispose();
    final second = reopen();
    addTearDown(second.dispose);
    expect((await second.read(restTimerProvider.future))?.deadline, deadline);
  });
}
