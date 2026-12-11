import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../design_system/theme/tone_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../data/exercise_media_cache.dart';
import '../data/exercise_media_catalog.dart';

class ExerciseDemo extends StatelessWidget {
  const ExerciseDemo({required this.exerciseId, super.key});
  final String exerciseId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
        _VideoDemo(video),
      _ => const SizedBox.shrink(),
    };
  }
}

class _VideoDemo extends ConsumerStatefulWidget {
  const _VideoDemo(this.video);
  final VerifiedExerciseVideo video;

  @override
  ConsumerState<_VideoDemo> createState() => _VideoDemoState();
}

class _VideoDemoState extends ConsumerState<_VideoDemo> {
  AppLifecycleListener? lifecycle;
  DownloadLease? download;
  VideoPlayerController? player;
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

  Future<void> _load() async {
    final task = ref.read(exerciseMediaCacheProvider).get(widget.video);
    setState(() {
      download = task;
      unavailable = false;
    });
    VideoPlayerController? controller;
    try {
      final file = await task.file;
      if (!mounted || download != task) return;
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
    if (controller == null) {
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
            TextButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.play_circle_outline),
              label: Text(l10n.exerciseDemo),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.lg),
        AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, playback, _) => IconButton(
                tooltip: playback.isPlaying ? l10n.pauseDemo : l10n.playDemo,
                icon: Icon(playback.isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: playback.isPlaying
                    ? controller.pause
                    : controller.play,
              ),
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse(VerifiedExerciseVideo.licenseUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(
                '${widget.video.author} · wger · ${VerifiedExerciseVideo.license}',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
