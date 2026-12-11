import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../bootstrap/providers.dart';
import '../../../design_system/components/feedback.dart';
import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../schedule/domain/calendar_date.dart';
import '../../timer/application/rest_timer.dart';
import '../data/backup_repository.dart';

enum _Export { backup, measurements, workouts }

enum _Destination { share, save }

class BackupSettings extends ConsumerStatefulWidget {
  const BackupSettings({super.key});

  @override
  ConsumerState<BackupSettings> createState() => _BackupSettingsState();
}

class _BackupSettingsState extends ConsumerState<BackupSettings> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.xl),
        Text(l10n.backup, style: Theme.of(context).textTheme.titleMedium),
        if (busy) const LinearProgressIndicator(),
        ListTile(
          title: Text(l10n.exportBackup),
          onTap: busy ? null : () => _run(() => _export(_Export.backup)),
        ),
        ListTile(
          title: Text(l10n.exportMeasurements),
          onTap: busy ? null : () => _run(() => _export(_Export.measurements)),
        ),
        ListTile(
          title: Text(l10n.exportWorkouts),
          onTap: busy ? null : () => _run(() => _export(_Export.workouts)),
        ),
        ListTile(
          title: Text(l10n.importBackup),
          onTap: busy ? null : () => _run(_import),
        ),
        ListTile(
          title: Text(l10n.rollbackBackup),
          onTap: busy ? null : () => _run(_shareRollback),
        ),
      ],
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await ref.read(programReadyProvider.future);
      if (mounted) await action();
    } on FormatException {
      if (mounted)
        showMessage(context, AppLocalizations.of(context).invalidBackup);
    } on Exception {
      if (mounted)
        showMessage(context, AppLocalizations.of(context).couldNotSave);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _export(_Export type) async {
    final l10n = AppLocalizations.of(context);
    final destination = await showDialog<_Destination>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.exportWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _Destination.save),
            child: Text(l10n.saveFile),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _Destination.share),
            child: Text(l10n.shareFile),
          ),
        ],
      ),
    );
    if (destination == null || !mounted) return;
    final repo = ref.read(backupRepositoryProvider);
    final content = await switch (type) {
      _Export.backup => repo.snapshot().then((snapshot) => snapshot.encode()),
      _Export.measurements => repo.measurementCsv(),
      _Export.workouts => repo.workoutCsv(),
    };
    final date = CalendarDate.fromLocal(DateTime.now()).iso;
    final json = type == _Export.backup;
    final filename = 'tone-${type.name}-$date.${json ? 'json' : 'csv'}';
    final mime = json ? 'application/json' : 'text/csv';
    if (destination == _Destination.save) {
      final uri = await FilePicker.saveFile(
        fileName: filename,
        bytes: utf8.encode(content),
        mimeType: mime,
      );
      if (uri != null && mounted) showMessage(context, l10n.exportSaved);
    } else {
      await _share(content, filename, mime);
    }
  }

  Future<void> _import() async {
    final l10n = AppLocalizations.of(context);
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null || !mounted) return;
    if ((file.lengthSync() ?? 0) > maxBackupBytes)
      throw const FormatException('Backup too large');
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (bytes.length + chunk.length > maxBackupBytes)
        throw const FormatException('Backup too large');
      bytes.add(chunk);
    }
    final incoming = await compute(BackupSnapshot.decode, bytes.takeBytes());
    if (!mounted) return;
    final repo = ref.read(backupRepositoryProvider);
    await repo.validateReferences(incoming);
    if (!mounted) return;
    final mode = await showDialog<RestoreMode>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.importBackup),
        content: Text(
          '${l10n.backupSummary(incoming.sessions.length, incoming.visibleSetCount, incoming.visibleMeasurementCount)}'
          '\n\n${l10n.restoreChoice}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, RestoreMode.replace),
            child: Text(l10n.replace),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, RestoreMode.merge),
            child: Text(l10n.merge),
          ),
        ],
      ),
    );
    if (mode == null || !mounted) return;
    if (mode == RestoreMode.replace &&
        !await confirmAction(
          context,
          l10n.confirmReplace,
          action: l10n.replace,
        ))
      return;
    if (!mounted) return;
    if (mode == RestoreMode.replace)
      await ref.read(restTimerProvider.notifier).skip();
    await repo.restore(
      incoming,
      mode,
      rollback: (snapshot) async {
        final file = await _rollbackFile();
        final temporary = File('${file.path}.tmp');
        await temporary.writeAsString(snapshot.encode(), flush: true);
        await temporary.rename(file.path);
      },
    );
    if (mounted) showMessage(context, l10n.restored);
  }

  Future<File> _rollbackFile() async => File(
    p.join((await getApplicationSupportDirectory()).path, 'tone-rollback.json'),
  );

  Future<void> _shareRollback() async {
    final l10n = AppLocalizations.of(context);
    final file = await _rollbackFile();
    if (!mounted) return;
    if (!await file.exists()) {
      if (mounted) showMessage(context, l10n.noRollback);
      return;
    }
    if (mounted &&
        await confirmAction(
          context,
          l10n.exportWarning,
          action: l10n.shareFile,
        )) {
      await _share(
        await file.readAsString(),
        'tone-rollback.json',
        'application/json',
      );
    }
  }

  Future<void> _share(String content, String name, String mime) async {
    final cache = await getTemporaryDirectory();
    final exports = Directory(p.join(cache.path, 'tone-exports'));
    await exports.create(recursive: true);
    final cutoff = DateTime.now().subtract(const Duration(days: 1));
    await for (final entry in exports.list(followLinks: false)) {
      if (entry is Directory &&
          (await entry.stat()).modified.isBefore(cutoff)) {
        await entry.delete(recursive: true);
      }
    }
    final directory = await exports.createTemp();
    final file = await File(p.join(directory.path, name))
        .writeAsString(content, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, mimeType: mime)]),
    );
  }
}
