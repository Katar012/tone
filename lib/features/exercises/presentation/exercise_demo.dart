import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../data/exercise_media_cache.dart';
import '../data/exercise_media_catalog.dart';
import '../data/wger_catalog.dart';

class ExerciseDemo extends ConsumerWidget {
  const ExerciseDemo({required this.exerciseId, super.key});
  final String exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (exerciseId.startsWith('wger-')) {
      final exercise = ref.watch(wgerCatalogProvider).value?[exerciseId];
      return exercise == null ? const SizedBox.shrink() : WgerDemo(exercise);
    }
    return switch (exerciseMedia[exerciseId]) {
      LocalExerciseIllustration(:final asset) => Padding(
        padding: const EdgeInsets.only(top: Space.lg),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ToneColors.dark.secondaryBackground,
            borderRadius: BorderRadius.circular(Corners.medium),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: SvgPicture.asset(
              asset,
              semanticsLabel: l10n.positionReference,
            ),
          ),
        ),
      ),
      final VerifiedExerciseVideo video when remoteExerciseMediaEnabled =>
        _MediaDemo(video.resource),
      _ => const SizedBox.shrink(),
    };
  }
}

class WgerDemo extends StatelessWidget {
  const WgerDemo(this.exercise, {super.key});
  final WgerExercise exercise;

  @override
  Widget build(BuildContext context) {
    if (!remoteExerciseMediaEnabled) return const SizedBox.shrink();
    final media = exercise.video ?? exercise.image;
    return media == null
        ? const SizedBox.shrink()
        : _MediaDemo(
            media,
            fallback: exercise.video == null ? null : exercise.image,
          );
  }
}

class _MediaDemo extends ConsumerStatefulWidget {
  const _MediaDemo(this.media, {this.fallback});
  final WgerMedia media;
  final WgerMedia? fallback;
  @override
  ConsumerState<_MediaDemo> createState() => _MediaDemoState();
}

class _MediaDemoState extends ConsumerState<_MediaDemo> {
  AppLifecycleListener? lifecycle;
  DownloadLease? download;
  VideoPlayerController? player;
  File? image;
  WgerMedia? shownMedia;
  bool unavailable = false;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onInactive: _pause);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) _pause();
  }

  void _pause() {
    final controller = player;
    if (controller != null) unawaited(controller.pause());
  }

  @override
  void dispose() {
    lifecycle?.dispose();
    download?.cancel();
    final controller = player;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  Future<void> _load(WgerMedia media) async {
    final task = ref.read(exerciseMediaCacheProvider).get(media);
    setState(() {
      download = task;
      unavailable = false;
    });
    VideoPlayerController? controller;
    try {
      final file = await task.file;
      if (!mounted || download != task) return;
      if (!media.video) {
        setState(() {
          image = file;
          shownMedia = media;
          download = null;
        });
        return;
      }
      controller = VideoPlayerController.file(file);
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(true);
      if (!mounted || download != task) return;
      if (!MediaQuery.disableAnimationsOf(context) &&
          TickerMode.valuesOf(context).enabled &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await controller.play();
      }
      if (!mounted || download != task) return;
      final ready = controller;
      setState(() {
        player = ready;
        shownMedia = media;
        download = null;
      });
      controller = null;
    } on Exception {
      if (mounted && download == task) {
        setState(() {
          download = null;
          unavailable = true;
        });
      }
    } finally {
      task.cancel();
      await controller?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = player;
    final task = download;
    if (controller == null && image == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (unavailable) Text(l10n.demoUnavailable),
          if (task != null) ...[
            const LinearProgressIndicator(),
            TextButton(
              onPressed: () {
                task.cancel();
                setState(() => download = null);
              },
              child: Text(l10n.cancel),
            ),
          ] else
            Wrap(
              children: [
                TextButton.icon(
                  onPressed: () => _load(widget.media),
                  icon: Icon(
                    widget.media.video
                        ? Icons.play_circle_outline
                        : Icons.image_outlined,
                  ),
                  label: Text(
                    widget.media.video
                        ? l10n.exerciseDemo
                        : l10n.showReferenceImage,
                  ),
                ),
                if (widget.fallback case final fallback?)
                  TextButton(
                    onPressed: () => _load(fallback),
                    child: Text(l10n.showReferenceImage),
                  ),
              ],
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.lg),
        if (controller != null)
          AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: VideoPlayer(controller),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: Image.file(
              image!,
              fit: BoxFit.contain,
              semanticLabel: l10n.positionReference,
              errorBuilder: (_, _, _) => Text(l10n.demoUnavailable),
            ),
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (controller != null)
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, playback, _) => IconButton(
                  tooltip: playback.isPlaying ? l10n.pauseDemo : l10n.playDemo,
                  icon: Icon(
                    playback.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                  onPressed: playback.isPlaying
                      ? controller.pause
                      : controller.play,
                ),
              ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse(shownMedia!.licenseUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(
                '${shownMedia!.author} · wger · ${shownMedia!.license}',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
