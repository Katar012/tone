import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../bootstrap/providers.dart';
import '../../../core/database/tone_database.dart';
import '../../settings/data/preferences.dart';
import '../data/rest_alerts.dart';

enum RestStatus { idle, running, paused, completed, cancelled }

extension RestTimerState on TimerState {
  RestStatus get mode => RestStatus.values.byName(status);

  Duration remaining(DateTime now) {
    final ms = mode == RestStatus.running
        ? deadline!.difference(now).inMilliseconds
        : remainingMs;
    return Duration(milliseconds: ms.clamp(0, maxRestSeconds * 1000));
  }
}

const maxRestSeconds = 3600;
final restTimerProvider = AsyncNotifierProvider<RestTimer, TimerState?>(
  RestTimer.new,
);

class RestTimer extends AsyncNotifier<TimerState?> {
  Timer? _alarm;
  Future<void> _pending = Future.value();
  ToneDatabase get _db => ref.read(databaseProvider);
  RestAlerts get _alerts => ref.read(restAlertsProvider);
  Preferences get _preferences =>
      ref.read(preferencesProvider).value ?? const Preferences();

  @override
  Future<TimerState?> build() async {
    ref.onDispose(() => _alarm?.cancel());
    final timer = await ref
        .watch(databaseProvider)
        .select(_db.timerStates)
        .getSingleOrNull();
    if (timer?.mode != RestStatus.running) return timer;
    if (timer!.remaining(DateTime.now()) == Duration.zero) {
      final complete = _settled(timer, RestStatus.completed);
      await _db.into(_db.timerStates).insertOnConflictUpdate(complete);
      return complete;
    }
    _arm(timer);
    return timer;
  }

  Future<void> start(
    String day,
    int seconds,
    RestNotice notice, {
    String? setKey,
  }) => _queue(() async {
    final duration = seconds.clamp(1, maxRestSeconds);
    final now = DateTime.now().toUtc();
    await _schedule(
      TimerState(
        id: 1,
        token: const Uuid().v4(),
        dayId: day,
        setKey: setKey,
        status: RestStatus.running.name,
        configuredSeconds: duration,
        remainingMs: duration * 1000,
        startedAt: now,
        deadline: now.add(Duration(seconds: duration)),
        nativeAlert: false,
      ),
      notice,
    );
  });

  Future<void> pause() => _queue(() async {
    final timer = state.value;
    if (timer?.mode != RestStatus.running) return;
    final remaining = timer!.remaining(DateTime.now());
    await _alerts.cancel();
    await _persist(
      _settled(
        timer,
        remaining == Duration.zero ? RestStatus.completed : RestStatus.paused,
        remainingMs: remaining.inMilliseconds,
      ),
    );
  });

  Future<void> resume(RestNotice notice) => _queue(() async {
    final timer = state.value;
    if (timer?.mode != RestStatus.paused) return;
    final now = DateTime.now().toUtc();
    await _schedule(
      timer!.copyWith(
        status: RestStatus.running.name,
        deadline: Value(now.add(Duration(milliseconds: timer.remainingMs))),
      ),
      notice,
    );
  });

  Future<void> adjust(int seconds, RestNotice notice) => _queue(() async {
    final timer = state.value;
    if (timer == null ||
        (timer.mode != RestStatus.running && timer.mode != RestStatus.paused))
      return;
    final remaining =
        (timer.remaining(DateTime.now()).inMilliseconds + seconds * 1000).clamp(
          0,
          maxRestSeconds * 1000,
        );
    if (remaining == 0) {
      await _alerts.cancel();
      await _persist(_settled(timer, RestStatus.completed));
      await _alerts.foreground(_preferences);
    } else if (timer.mode == RestStatus.paused) {
      await _persist(timer.copyWith(remainingMs: remaining));
    } else {
      await _schedule(
        timer.copyWith(
          remainingMs: remaining,
          deadline: Value(
            DateTime.now().toUtc().add(Duration(milliseconds: remaining)),
          ),
        ),
        notice,
      );
    }
  });

  Future<void> reset() => _queue(() async {
    final timer = state.value;
    if (timer == null) return;
    await _alerts.cancel();
    await _persist(
      _settled(
        timer,
        RestStatus.idle,
        remainingMs: timer.configuredSeconds * 1000,
      ),
    );
  });

  Future<void> skip({String? day}) => _queue(() async {
    final timer = state.value;
    if (timer == null || (day != null && timer.dayId != day)) return;
    await _alerts.cancel();
    await _persist(_settled(timer, RestStatus.cancelled));
  });

  TimerState _settled(
    TimerState timer,
    RestStatus mode, {
    int remainingMs = 0,
  }) => timer.copyWith(
    status: mode.name,
    remainingMs: remainingMs,
    deadline: const Value(null),
    nativeAlert: mode == RestStatus.completed && timer.nativeAlert,
  );

  Future<void> _schedule(TimerState timer, RestNotice notice) async {
    _alarm?.cancel();
    await _alerts.cancel();
    // Persist the deadline before handing it to Android.
    await _persist(timer.copyWith(nativeAlert: true), arm: false);
    var native = false;
    try {
      native = await _alerts.schedule(timer.deadline!, _preferences, notice);
    } finally {
      await _persist(timer.copyWith(nativeAlert: native));
    }
  }

  Future<void> _persist(TimerState timer, {bool arm = true}) async {
    _alarm?.cancel();
    await _db.into(_db.timerStates).insertOnConflictUpdate(timer);
    state = AsyncData(timer);
    if (arm && timer.mode == RestStatus.running) _arm(timer);
  }

  void _arm(TimerState timer) {
    _alarm = Timer(timer.remaining(DateTime.now()), () {
      unawaited(
        _queue(() async {
          final current = state.value;
          if (current?.token != timer.token ||
              current?.deadline != timer.deadline ||
              current?.mode != RestStatus.running) {
            return;
          }
          if (current!.remaining(DateTime.now()) != Duration.zero) {
            _arm(current);
            return;
          }
          await _persist(_settled(current, RestStatus.completed));
          if (!current.nativeAlert) await _alerts.foreground(_preferences);
        }).onError<Exception>((_, _) {}),
      );
    });
  }

  Future<void> _queue(Future<void> Function() action) {
    final result = _pending.then((_) async {
      await future;
      await action();
    });
    _pending = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }
}
