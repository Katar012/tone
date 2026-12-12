import 'dart:async';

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
              for (var index = 0; index < labels.length; index++)
                _NavigationItem(
                  icon: icons[index],
                  label: labels[index],
                  selected: shell.currentIndex == index,
                  onTap: () => shell.goBranch(index),
                ),
              _NavigationItem(
                icon: 'options',
                label: l10n.options,
                tooltip: l10n.moreOptions,
                onTap: () => unawaited(_openOptions(context, l10n)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _openOptions(BuildContext context, AppLocalizations l10n) async {
  final route = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.insights_outlined),
            title: Text(l10n.progress),
            onTap: () => Navigator.pop(sheetContext, '/progress'),
          ),
          ListTile(
            leading: const Icon(Icons.tune_outlined),
            title: Text(l10n.settings),
            onTap: () => Navigator.pop(sheetContext, '/settings'),
          ),
        ],
      ),
    ),
  );
  if (route != null && context.mounted) unawaited(context.push(route));
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.tooltip,
  });

  final String icon, label;
  final bool selected;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Tooltip(
          message: tooltip ?? label,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: Space.sm,
                    horizontal: Space.xs,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ToneIcon(icon, color: color),
                      const SizedBox(height: Space.xs),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: color,
                          fontWeight: selected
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
        ),
      ),
    );
  }
}
