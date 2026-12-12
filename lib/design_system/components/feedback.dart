import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<bool> confirmAction(
  BuildContext context,
  String text, {
  String? action,
}) async {
  final l10n = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action ?? l10n.confirm),
            ),
          ],
        ),
      ) ??
      false;
}

Future<void> saveAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } on Exception {
    if (context.mounted) {
      showMessage(context, AppLocalizations.of(context).couldNotSave);
    }
  }
}
