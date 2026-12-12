import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../bootstrap/providers.dart';
import '../../settings/data/preferences.dart';
import 'exercise_media_catalog.dart';

final exerciseMediaCacheProvider = Provider((ref) {
  final cache = ExerciseMediaCache(
    maxMb: () => ref.read(preferencesProvider).value?.cacheMb ?? defaultCacheMb,
  );
  ref.onDispose(cache.close);
  return cache;
});

class DownloadLease {
  const DownloadLease(this.file, this.cancel);
  final Future<File> file;
  final void Function() cancel;
}

class _Download {
  final aborted = Completer<void>();
  late final Future<File> file;
  int listeners = 0;
}

class ExerciseMediaCache {
  ExerciseMediaCache({required this.maxMb});
  final int Function() maxMb;
  final _client = http.Client();
  final _pending = <String, _Download>{};
  bool _clearing = false;

  Future<Directory> _directory() async => Directory(
    p.join((await getTemporaryDirectory()).path, 'tone-exercise-media'),
  ).create(recursive: true);

  DownloadLease get(WgerMedia entry) {
    if (_clearing || !remoteExerciseMediaEnabled) {
      return DownloadLease(
        Future<File>.error(const FileSystemException('Cache unavailable')),
        () {},
      );
    }
    final key = '${entry.exercise}-${sha256.convert(entry.url.codeUnits)}';
    final transfer = _pending.putIfAbsent(key, () {
      final job = _Download();
      job.file = _get(entry, job, key).whenComplete(() => _pending.remove(key));
      return job;
    });
    transfer.listeners++;
    var released = false;
    return DownloadLease(transfer.file, () {
      if (released) return;
      released = true;
      if (--transfer.listeners == 0 && !transfer.aborted.isCompleted) {
        transfer.aborted.complete();
      }
    });
  }

  Future<File> _get(WgerMedia entry, _Download job, String key) async {
    final uri = Uri.parse(entry.url);
    final prefix = entry.video
        ? '/media/exercise-video/'
        : '/media/exercise-images/';
    if (uri.scheme != 'https' ||
        uri.host != 'wger.de' ||
        !uri.path.startsWith(prefix) ||
        !RegExp(r'^[a-z0-9-]+$').hasMatch(entry.exercise)) {
      throw const FormatException('Invalid media origin');
    }
    final directory = await _directory();
    final file = File(
      p.join(directory.path, '$key.${entry.video ? 'mp4' : 'img'}'),
    );
    if (await file.exists()) {
      await file.setLastModified(DateTime.now());
      return file;
    }
    final part = File('${file.path}.part');
    try {
      final request = http.AbortableRequest(
        'GET',
        uri,
        abortTrigger: job.aborted.future,
      )..followRedirects = false;
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
      final maxBytes = entry.video ? 20 * 1024 * 1024 : 4 * 1024 * 1024;
      final contentType = response.headers['content-type']?.split(';').first;
      final types = entry.video
          ? const {'video/mp4'}
          : const {'image/jpeg', 'image/png', 'image/webp'};
      final advertised = response.contentLength;
      if (response.statusCode != 200 ||
          !types.contains(contentType) ||
          (advertised != null &&
              (advertised > maxBytes ||
                  (entry.bytes != null && advertised != entry.bytes)))) {
        throw const FormatException('Invalid media response');
      }
      final sink = part.openWrite();
      var received = 0;
      try {
        await for (final bytes in response.stream.timeout(
          const Duration(seconds: 20),
        )) {
          received += bytes.length;
          if (received > (entry.bytes ?? maxBytes)) {
            throw const FormatException('Media exceeds expected size');
          }
          sink.add(bytes);
        }
      } finally {
        await sink.close();
      }
      final digest = entry.digest;
      if (received == 0 ||
          (entry.bytes != null && received != entry.bytes) ||
          (digest != null &&
              (await sha256.bind(part.openRead()).first).toString() !=
                  digest)) {
        throw const FormatException('Media checksum mismatch');
      }
      if (job.aborted.isCompleted) {
        throw const FileSystemException('Download cancelled');
      }
      await part.rename(file.path);
      await trim();
      return file;
    } finally {
      if (!job.aborted.isCompleted) job.aborted.complete();
      if (await part.exists()) await part.delete();
    }
  }

  Future<void> trim() async {
    final root = await _directory();
    final inactive = <({File file, FileStat stat})>[];
    var size = 0;
    await for (final file in root.list(followLinks: false)) {
      if (file is! File || !{'.mp4', '.img'}.contains(p.extension(file.path))) {
        continue;
      }
      final stat = await file.stat();
      size += stat.size;
      if (!_pending.keys.any(
        (key) => p.basenameWithoutExtension(file.path) == key,
      )) {
        inactive.add((file: file, stat: stat));
      }
    }
    inactive.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    for (final item in inactive) {
      if (size <= maxMb() * 1024 * 1024) break;
      if (await item.file.exists()) await item.file.delete();
      size -= item.stat.size;
    }
  }

  Future<void> clear() async {
    if (_clearing) return;
    _clearing = true;
    try {
      final transfers = _pending.values.toList();
      for (final transfer in transfers) {
        if (!transfer.aborted.isCompleted) transfer.aborted.complete();
      }
      for (final transfer in transfers) {
        try {
          await transfer.file;
        } on Exception {
          // Cancellation or a failed fetch leaves no final file behind.
        }
      }
      final root = await _directory();
      await root.delete(recursive: true);
    } finally {
      _clearing = false;
    }
  }

  void close() {
    for (final transfer in _pending.values) {
      if (!transfer.aborted.isCompleted) transfer.aborted.complete();
    }
    _pending.clear();
    _client.close();
  }
}
