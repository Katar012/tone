import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../settings/data/preferences.dart';

typedef RestNotice = ({String channel, String title, String body});

final restAlertsProvider = Provider((ref) {
  final alerts = RestAlerts();
  ref.onDispose(() => unawaited(alerts.dispose()));
  return alerts;
});

class RestAlerts {
  final _notifications = FlutterLocalNotificationsPlugin();
  AudioPlayer? _player;
  Future<bool?>? _initialization;
  static const _notificationId = 25;

  Future<AndroidFlutterLocalNotificationsPlugin?> _android() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      await (_initialization ??= _notifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_rest_notification'),
        ),
      ));
      return _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
    } on PlatformException {
      _initialization = null;
      return null;
    } on MissingPluginException {
      return null;
    } on Object {
      _initialization = null;
      return null;
    }
  }

  Future<void> requestPermissions() async {
    final android = await _android();
    if (android == null) return;
    try {
      if (await android.areNotificationsEnabled() != true) {
        await android.requestNotificationsPermission();
      }
      if (await android.canScheduleExactNotifications() != true) {
        await android.requestExactAlarmsPermission();
      }
    } on Object {
      // Permission prompts are best-effort. Timers still work in the
      // foreground when a platform does not expose one of these settings.
    }
  }

  Future<bool> schedule(
    DateTime deadline,
    Preferences preferences,
    RestNotice notice,
  ) async {
    final android = await _android();
    if (android == null ||
        await android.areNotificationsEnabled() != true ||
        !deadline.isAfter(DateTime.now())) {
      return false;
    }
    final sound = preferences.sound;
    final vibration = preferences.vibrate;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'rest_v1_${sound ? 1 : 0}_${vibration ? 1 : 0}',
        notice.channel,
        importance: sound || vibration ? Importance.high : Importance.low,
        priority: sound || vibration ? Priority.high : Priority.low,
        playSound: sound,
        sound: sound
            ? const RawResourceAndroidNotificationSound('rest_done')
            : null,
        enableVibration: vibration,
        vibrationPattern: vibration
            ? Int64List.fromList([0, 250, 100, 250])
            : null,
        audioAttributesUsage: AudioAttributesUsage.notification,
        category: AndroidNotificationCategory.reminder,
      ),
    );
    final exact = await android.canScheduleExactNotifications() == true;
    Future<void> post(AndroidScheduleMode mode) => _notifications.zonedSchedule(
      id: _notificationId,
      scheduledDate: tz.TZDateTime.from(deadline, tz.UTC),
      notificationDetails: details,
      androidScheduleMode: mode,
      title: notice.title,
      body: notice.body,
    );
    try {
      await post(
        exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } on PlatformException {
      if (!exact || !deadline.isAfter(DateTime.now())) return false;
      try {
        await post(AndroidScheduleMode.inexactAllowWhileIdle);
        return true;
      } on PlatformException {
        return false;
      }
    }
  }

  Future<void> cancel() async {
    if (await _android() != null) {
      await _notifications.cancel(id: _notificationId);
    }
  }

  Future<void> foreground(Preferences preferences) async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (preferences.vibrate) await HapticFeedback.heavyImpact();
    if (preferences.sound) {
      final player = _player ??= AudioPlayer();
      await player.play(AssetSource('audio/rest_done.wav'));
    }
  }

  Future<void> dispose() async => _player?.dispose();
}
