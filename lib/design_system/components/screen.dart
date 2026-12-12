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
    super.key,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final bool settings;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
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
    ),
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
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.xl),
    children: children,
  );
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
    return Container(
      margin: const EdgeInsets.only(bottom: Space.lg),
      child: Material(
        color: tone.raised,
        borderRadius: BorderRadius.circular(Corners.medium),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.sm,
            Space.md,
            Space.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.xl),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class ToneLoading extends StatelessWidget {
  const ToneLoading({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: CircularProgressIndicator(
      semanticsLabel: AppLocalizations.of(context).loading,
    ),
  );
}
