import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../bootstrap/providers.dart';
import '../design_system/components/tone_icon.dart';
import '../design_system/theme/tone_theme.dart';
import '../features/progress/presentation/progress_screen.dart';
import '../features/exercises/presentation/exercise_library.dart';
import '../features/schedule/presentation/schedule_screen.dart';
import '../features/settings/data/preferences.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/timer/application/rest_timer.dart';
import '../features/workout/presentation/workout_screen.dart';
import '../l10n/app_localizations.dart';

final toneRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/schedule',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _ToneNavigation(shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/schedule',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ScheduleScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/exercises',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: ExerciseLibrary()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/workout',
                pageBuilder: (context, state) => NoTransitionPage(
                  child: WorkoutScreen(day: state.uri.queryParameters['day']),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/progress',
        builder: (context, state) => const ProgressScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class ToneApp extends ConsumerWidget {
  const ToneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(restTimerProvider.notifier);
    final preferences =
        ref.watch(preferencesProvider).value ?? const Preferences();
    return MaterialApp.router(
      title: 'TONE',
      routerConfig: ref.watch(toneRouterProvider),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: toneTheme(Brightness.light),
      darkTheme: toneTheme(Brightness.dark),
      locale: preferences.language == AppLanguage.system
          ? null
          : Locale(preferences.language.name),
      themeMode: ThemeMode.values.byName(preferences.appearance.name),
      themeAnimationDuration: Duration.zero,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: toneOverlays(Theme.of(context).brightness),
        child: child!,
      ),
    );
  }
}

class _ToneNavigation extends StatelessWidget {
  const _ToneNavigation(this.shell);
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final labels = [l10n.calendar, l10n.exerciseLibrary, l10n.routine];
    const icons = ['calendar', 'exercises', 'routine'];

    return Scaffold(
      body: shell,
      bottomNavigationBar: ColoredBox(
        color: theme.extension<ToneColors>()!.secondaryBackground,
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              ...List.generate(labels.length, (index) {
                final active = shell.currentIndex == index;
                final color = active
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: active,
                    child: InkWell(
                      onTap: () => shell.goBranch(index),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: Space.sm,
                            horizontal: Space.xs,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ToneIcon(icons[index], color: color),
                              const SizedBox(height: Space.xs),
                              Text(
                                labels[index],
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: color,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
              PopupMenuButton<String>(
                tooltip: l10n.moreOptions,
                icon: const Icon(Icons.more_horiz),
                onSelected: (route) => context.push(route),
                itemBuilder: (_) => [
                  PopupMenuItem(value: '/progress', child: Text(l10n.progress)),
                  PopupMenuItem(value: '/settings', child: Text(l10n.settings)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
