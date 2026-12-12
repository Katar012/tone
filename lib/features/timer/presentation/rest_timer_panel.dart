import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/tone_database.dart';
import '../../../design_system/components/feedback.dart';
import '../../../design_system/components/tone_icon.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../application/rest_timer.dart';
import '../data/rest_alerts.dart';

RestNotice restNotice(AppLocalizations l10n) => (
  channel: l10n.timer,
  title: l10n.timerDone,
  body: l10n.timerNotificationBody,
);

class RestTimerPanel extends ConsumerWidget {
  const RestTimerPanel({
    required this.day,
    required this.defaultSeconds,
    super.key,
  });
  final String day;
  final int defaultSeconds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final snapshot = ref.watch(restTimerProvider);
    final current = snapshot.value;
    final timer = current?.dayId == day ? current : null;
    final mode = timer?.mode ?? RestStatus.idle;
    final controller = ref.read(restTimerProvider.notifier);
    final configured = timer?.configuredSeconds ?? defaultSeconds;
    final otherRunning = timer == null && current?.mode == RestStatus.running;
    final canEdit =
        !snapshot.isLoading &&
        !otherRunning &&
        mode != RestStatus.running &&
        mode != RestStatus.paused;
    final notice = restNotice(l10n);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: Space.md),
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.md,
        Space.lg,
        Space.sm,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).extension<ToneColors>()!.secondaryBackground,
        borderRadius: BorderRadius.circular(Corners.large),
        border: Border.all(
          color: Theme.of(context)
              .extension<ToneColors>()!
              .grid
              .withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        children: [
          Text(l10n.timer, style: Theme.of(context).textTheme.labelLarge),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: l10n.timerSubtract,
                onPressed: canEdit
                    ? () => saveAction(
                        context,
                        () => controller.configure(day, configured - 15),
                      )
                    : null,
                icon: ToneIcon(
                  'minus',
                  size: 20,
                  color: canEdit ? null : Theme.of(context).disabledColor,
                ),
              ),
              Flexible(
                child: TextButton(
                  onPressed: canEdit
                      ? () async {
                          final value = await pickRestSeconds(
                            context,
                            configured,
                          );
                          if (value != null && context.mounted) {
                            await saveAction(
                              context,
                              () => controller.configure(day, value),
                            );
                          }
                        }
                      : null,
                  child: _Countdown(timer: timer, idleSeconds: configured),
                ),
              ),
              IconButton(
                tooltip: l10n.timerAdd,
                onPressed: canEdit
                    ? () => saveAction(
                        context,
                        () => controller.configure(day, configured + 15),
                      )
                    : null,
                icon: ToneIcon(
                  'plus',
                  size: 20,
                  color: canEdit ? null : Theme.of(context).disabledColor,
                ),
              ),
            ],
          ),
          if (mode == RestStatus.completed)
            Text(
              l10n.timerDone,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).extension<ToneColors>()!.positive,
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: switch (mode) {
                  RestStatus.running => l10n.timerPause,
                  RestStatus.paused => l10n.timerResume,
                  _ => l10n.timerStart,
                },
                onPressed: snapshot.isLoading || otherRunning
                    ? null
                    : () => saveAction(context, switch (mode) {
                        RestStatus.running => controller.pause,
                        RestStatus.paused => () => controller.resume(notice),
                        _ => () => controller.start(day, configured, notice),
                      }),
                icon: Icon(
                  mode == RestStatus.running ? Icons.pause : Icons.play_arrow,
                ),
              ),
              IconButton(
                tooltip: l10n.timerReset,
                onPressed: timer == null || mode == RestStatus.running
                    ? null
                    : () => saveAction(context, controller.reset),
                icon: const Icon(Icons.restart_alt),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Countdown extends StatefulWidget {
  const _Countdown({required this.timer, required this.idleSeconds});
  final TimerState? timer;
  final int idleSeconds;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? tick;

  @override
  void initState() {
    super.initState();
    _startTick();
  }

  @override
  void didUpdateWidget(covariant _Countdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timer?.mode != widget.timer?.mode) _startTick();
  }

  void _startTick() {
    tick?.cancel();
    if (widget.timer?.mode == RestStatus.running) {
      tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (TickerMode.valuesOf(context).enabled) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timer = widget.timer;
    final ms = timer?.remaining(DateTime.now()).inMilliseconds;
    final seconds = ms == null || timer?.mode == RestStatus.cancelled
        ? widget.idleSeconds
        : (ms + 999) ~/ 1000;
    final format = NumberFormat('00', AppLocalizations.of(context).localeName);
    return Text(
      '${format.format(seconds ~/ 60)}:${format.format(seconds % 60)}',
      style: Theme.of(context).textTheme.displaySmall?.copyWith(
        color: timer?.mode == RestStatus.running
            ? Theme.of(context).colorScheme.primary
            : null,
      ),
    );
  }
}

Future<int?> pickRestSeconds(
  BuildContext context,
  int initial, {
  bool allowDefault = false,
}) async {
  final l10n = AppLocalizations.of(context);
  final key = GlobalKey<FormState>();
  var text = '$initial';
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.timerDuration),
      content: Form(
        key: key,
        child: TextFormField(
          initialValue: text,
          keyboardType: TextInputType.number,
          onChanged: (value) => text = value,
          validator: (text) {
            final seconds = int.tryParse(text?.trim() ?? '');
            return seconds == null || seconds < 1 || seconds > maxRestSeconds
                ? l10n.invalidNumber
                : null;
          },
        ),
      ),
      actions: [
        if (allowDefault)
          TextButton(
            onPressed: () => Navigator.pop(context, 0),
            child: Text(l10n.prescribedRest),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) {
              Navigator.pop(context, int.parse(text.trim()));
            }
          },
          child: Text(l10n.save),
        ),
      ],
    ),
  );
}
