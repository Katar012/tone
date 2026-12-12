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
import '../features/timer/data/rest_alerts.dart';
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

class ToneApp extends ConsumerStatefulWidget {
  const ToneApp({super.key});

  @override
  ConsumerState<ToneApp> createState() => _ToneAppState();
}

class _ToneAppState extends ConsumerState<ToneApp> {
  bool _permissionPromptScheduled = false;

  @override
  Widget build(BuildContext context) {
    final preferenceState = ref.watch(preferencesProvider);
    final preferences = preferenceState.value ?? const Preferences();
    _maybeRequestTimerPermissions(preferenceState.value);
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

  void _maybeRequestTimerPermissions(Preferences? preferences) {
    if (preferences == null ||
        preferences.timerPermissionsAsked ||
        _permissionPromptScheduled) {
      return;
    }
    _permissionPromptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_requestTimerPermissions());
    });
  }

  Future<void> _requestTimerPermissions() async {
    await ref.read(restAlertsProvider).requestPermissions();
    if (!mounted) return;
    await ref
        .read(preferenceStoreProvider)
        .set('timerPermissionsAsked', 'true');
  }
}

class _ToneNavigation extends StatefulWidget {
  const _ToneNavigation(this.shell);
  final StatefulNavigationShell shell;

  @override
  State<_ToneNavigation> createState() => _ToneNavigationState();
}

class _ToneNavigationState extends State<_ToneNavigation> {
  GoRouterDelegate? _routerDelegate;
  late int _selectedIndex = widget.shell.currentIndex;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final delegate = GoRouter.of(context).routerDelegate;
    if (!identical(_routerDelegate, delegate)) {
      _routerDelegate?.removeListener(_syncWithRoute);
      _routerDelegate = delegate;
      _routerDelegate!.addListener(_syncWithRoute);
    }
    _syncWithRoute();
  }

  @override
  void dispose() {
    _routerDelegate?.removeListener(_syncWithRoute);
    super.dispose();
  }

  void _syncWithRoute() {
    final index = switch (_routerDelegate?.currentConfiguration.uri.path) {
      '/schedule' => 0,
      '/exercises' => 1,
      '/workout' => 2,
      _ => null,
    };
    if (index != null && index != _selectedIndex && mounted) {
      setState(() => _selectedIndex = index);
    }
  }

  void _select(int index) {
    widget.shell.goBranch(index);
    if (mounted && _selectedIndex != index) {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final labels = [l10n.calendar, l10n.exerciseLibrary, l10n.routine];
    const icons = ['calendar', 'exercises', 'routine'];

    return Scaffold(
      appBar: AppBar(title: Text(labels[_selectedIndex])),
      body: widget.shell,
      floatingActionButton: _selectedIndex == 0
          ? FloatingActionButton(
              tooltip: l10n.addExercise,
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: theme.colorScheme.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Corners.large),
              ),
              onPressed: () => _select(1),
              child: ToneIcon('plus', color: theme.colorScheme.onPrimary),
            )
          : const SizedBox.shrink(),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.extension<ToneColors>()!.secondaryBackground,
          border: Border(
            top: BorderSide(
              color: theme.extension<ToneColors>()!.grid.withValues(alpha: 0.7),
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(Space.sm, Space.xs, Space.sm, 0),
          child: Row(
            children: [
              for (var index = 0; index < labels.length; index++)
                _NavigationItem(
                  icon: icons[index],
                  label: labels[index],
                  selected: _selectedIndex == index,
                  onTap: () => _select(index),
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
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.xs,
          Space.sm,
          Space.xs,
          Space.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _OptionTile(
              icon: Icons.insights_outlined,
              label: l10n.progress,
              onTap: () => Navigator.pop(sheetContext, '/progress'),
            ),
            _OptionTile(
              icon: Icons.tune_outlined,
              label: l10n.settings,
              onTap: () => Navigator.pop(sheetContext, '/settings'),
            ),
          ],
        ),
      ),
    ),
  );
  if (route != null && context.mounted) unawaited(context.push(route));
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: Space.md),
    leading: Icon(icon),
    title: Text(label),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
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
        ? theme.colorScheme.primary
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
                constraints: const BoxConstraints(minHeight: 58),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: Space.xs,
                    horizontal: Space.xs,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.sm,
                      vertical: Space.xs,
                    ),
                    decoration: const BoxDecoration(),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ToneIcon(icon, color: color),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium?.copyWith(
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
      ),
    );
  }
}
