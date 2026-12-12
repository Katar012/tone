import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme/tone_theme.dart';

class ToneScreen extends StatelessWidget {
  const ToneScreen({
    required this.title,
    required this.body,
    this.actions = const [],
    this.settings = false,
    this.showAppBar = true,
    super.key,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final bool settings;
  final bool showAppBar;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: showAppBar
        ? AppBar(
            title: Text(title),
            actions: [
              ...actions,
              if (settings)
                IconButton(
                  tooltip: AppLocalizations.of(context).settings,
                  onPressed: () => context.push('/settings'),
                  icon: const Icon(Icons.more_horiz),
                ),
            ],
          )
        : null,
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: body,
        ),
      ),
    ),
  );
}

class InsetList extends StatelessWidget {
  const InsetList({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xxl),
    children: children,
  );
}

class ToneCard extends StatelessWidget {
  const ToneCard({
    required this.child,
    this.padding = const EdgeInsets.all(Space.md),
    this.margin = EdgeInsets.zero,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding, margin;

  @override
  Widget build(BuildContext context) {
    final tone = Theme.of(context).extension<ToneColors>()!;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Corners.large),
      side: BorderSide(color: tone.grid.withValues(alpha: 0.72)),
    );
    return Container(
      margin: margin,
      child: Material(
        color: tone.raised,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SettingsSection extends StatelessWidget {
  const SettingsSection({
    required this.title,
    required this.children,
    super.key,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tone = Theme.of(context).extension<ToneColors>()!;
    return ToneCard(
      margin: const EdgeInsets.only(bottom: Space.xl),
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.sm,
        Space.lg,
        Space.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: Space.xs, bottom: Space.sm),
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: tone.muted, letterSpacing: 0.35),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      vertical: Space.xxxl,
      horizontal: Space.lg,
    ),
    child: Center(
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          height: 1.35,
        ),
      ),
    ),
  );
}

class ToneLoading extends StatelessWidget {
  const ToneLoading({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: Theme.of(context).colorScheme.primary,
      semanticsLabel: AppLocalizations.of(context).loading,
    ),
  );
}
