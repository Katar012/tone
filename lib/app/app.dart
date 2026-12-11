import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/components/screen.dart';
import '../design_system/theme/tone_theme.dart';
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
                pageBuilder: (context, state) => NoTransitionPage(
                  child: _Section(AppLocalizations.of(context).schedule),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/workout',
                pageBuilder: (context, state) => NoTransitionPage(
                  child: _Section(AppLocalizations.of(context).workout),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/progress',
                pageBuilder: (context, state) => NoTransitionPage(
                  child: _Section(AppLocalizations.of(context).progress),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const _Settings(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class ToneApp extends ConsumerWidget {
  const ToneApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'TONE',
    routerConfig: ref.watch(toneRouterProvider),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: toneTheme(Brightness.light),
    darkTheme: toneTheme(Brightness.dark),
    themeMode: ThemeMode.dark,
    themeAnimationDuration: Duration.zero,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: toneOverlays(Theme.of(context).brightness),
      child: child!,
    ),
  );
}

class _ToneNavigation extends StatelessWidget {
  const _ToneNavigation(this.shell);
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final labels = [l10n.schedule, l10n.workout, l10n.progress];
    const icons = ['schedule', 'workout-treadmill', 'pie-chart'];

    return Scaffold(
      body: shell,
      bottomNavigationBar: ColoredBox(
        color: theme.extension<ToneColors>()!.secondaryBackground,
        child: SafeArea(
          top: false,
          child: Row(
            children: List.generate(labels.length, (index) {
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
                            SvgPicture.asset(
                              'assets/icons/${icons[index]}-svgrepo-com.svg',
                              width: 22,
                              height: 22,
                              colorFilter: ColorFilter.mode(
                                color,
                                BlendMode.srcIn,
                              ),
                              excludeFromSemantics: true,
                            ),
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
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => ToneScreen(
    title: title,
    body: Center(
      child: SvgPicture.asset(
        Theme.of(context).brightness == Brightness.dark
            ? 'assets/branding/tone_light.svg'
            : 'assets/branding/tone_dark.svg',
        width: 100,
        semanticsLabel: 'TONE',
      ),
    ),
  );
}

class _Settings extends StatelessWidget {
  const _Settings();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ToneScreen(
      title: l10n.settings,
      settings: false,
      body: InsetList(
        children: [
          ListTile(
            title: Text(l10n.attribution),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'TONE',
              applicationVersion: '0.1.0',
            ),
          ),
        ],
      ),
    );
  }
}
