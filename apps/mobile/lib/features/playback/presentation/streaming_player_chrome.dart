import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';

abstract interface class PlayerSystemUiController {
  Future<void> enterLandscapeImmersive();

  Future<void> restoreApplicationUi();
}

class SystemPlayerSystemUiController implements PlayerSystemUiController {
  const SystemPlayerSystemUiController();

  @override
  Future<void> enterLandscapeImmersive() async {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  Future<void> restoreApplicationUi() async {
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
}

@immutable
class PlayerQualityOption {
  const PlayerQualityOption({required this.id, required this.label});

  final String id;
  final String label;
}

@immutable
class PlayerSubtitleTrack {
  const PlayerSubtitleTrack({
    required this.id,
    required this.label,
    this.languageCode,
  });

  final String id;
  final String label;
  final String? languageCode;
}

enum PlayerDisplayMode {
  fit('Fit'),
  fill('Fill'),
  original('Original / Auto'),
  widescreen('16:9'),
  standard('4:3');

  const PlayerDisplayMode(this.label);

  final String label;
}

class StreamingPlayerChrome extends StatefulWidget {
  const StreamingPlayerChrome({
    required this.keyPrefix,
    required this.title,
    required this.video,
    required this.initialized,
    required this.playing,
    required this.buffering,
    required this.starting,
    required this.position,
    required this.duration,
    required this.aspectRatio,
    required this.playbackSpeed,
    required this.onBack,
    required this.onPlayPause,
    required this.onSeek,
    required this.onPlaybackSpeedChanged,
    this.onReplay,
    this.qualityOptions = const [],
    this.selectedQualityId,
    this.onQualitySelected,
    this.subtitleTracks = const [],
    this.selectedSubtitleId,
    this.onSubtitleSelected,
    this.controlsHideDelay = const Duration(milliseconds: 2500),
    this.swipeSeekThreshold = 24,
    super.key,
  }) : assert(
         qualityOptions.length == 0 || onQualitySelected != null,
         'Quality options require a selection callback.',
       ),
       assert(
         subtitleTracks.length == 0 || onSubtitleSelected != null,
         'Subtitle tracks require a selection callback.',
       );

  final String keyPrefix;
  final String title;
  final Widget? video;
  final bool initialized;
  final bool playing;
  final bool buffering;
  final bool starting;
  final Duration position;
  final Duration duration;
  final double aspectRatio;
  final double playbackSpeed;
  final VoidCallback onBack;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<double> onPlaybackSpeedChanged;
  final VoidCallback? onReplay;
  final List<PlayerQualityOption> qualityOptions;
  final String? selectedQualityId;
  final ValueChanged<String>? onQualitySelected;
  final List<PlayerSubtitleTrack> subtitleTracks;
  final String? selectedSubtitleId;
  final ValueChanged<String?>? onSubtitleSelected;
  final Duration controlsHideDelay;
  final double swipeSeekThreshold;

  @override
  State<StreamingPlayerChrome> createState() => _StreamingPlayerChromeState();
}

class _StreamingPlayerChromeState extends State<StreamingPlayerChrome> {
  static const _speeds = <double>[0.5, 0.75, 1, 1.25, 1.5, 2];

  Timer? _controlsTimer;
  Timer? _seekOverlayTimer;
  var _controlsVisible = true;
  Offset? _doubleTapPosition;
  Duration? _dragOrigin;
  Duration? _dragPreview;
  var _dragDistance = 0.0;
  String? _seekOverlay;
  var _displayMode = PlayerDisplayMode.fill;

  bool get _completed =>
      widget.duration > Duration.zero &&
      widget.position.inMilliseconds / widget.duration.inMilliseconds >= 0.9;

  @override
  void initState() {
    super.initState();
    _updateAutoHide();
  }

  @override
  void didUpdateWidget(covariant StreamingPlayerChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing ||
        oldWidget.initialized != widget.initialized ||
        oldWidget.starting != widget.starting) {
      _updateAutoHide();
    }
  }

  void _updateAutoHide() {
    _controlsTimer?.cancel();
    if (widget.initialized && widget.playing && !widget.starting) {
      _controlsTimer = Timer(widget.controlsHideDelay, () {
        if (mounted) setState(() => _controlsVisible = false);
      });
    } else if (!_controlsVisible && mounted) {
      setState(() => _controlsVisible = true);
    }
  }

  void _recordInteraction({bool keepVisible = true}) {
    _controlsTimer?.cancel();
    if (keepVisible && !_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    _updateAutoHide();
  }

  void _toggleControls() {
    _controlsTimer?.cancel();
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _updateAutoHide();
  }

  Duration _clampPosition(Duration value) {
    if (value < Duration.zero) return Duration.zero;
    if (widget.duration > Duration.zero && value > widget.duration) {
      return widget.duration;
    }
    return value;
  }

  void _seekBy(Duration delta) {
    if (!widget.initialized) return;
    final target = _clampPosition(widget.position + delta);
    widget.onSeek(target);
    _showSeekOverlay(delta.isNegative ? '−10 seconds' : '+10 seconds');
    _recordInteraction(keepVisible: false);
  }

  void _showSeekOverlay(String label, {Duration? preview}) {
    _seekOverlayTimer?.cancel();
    setState(() {
      _seekOverlay = label;
      _dragPreview = preview;
    });
    _seekOverlayTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _seekOverlay = null;
          _dragPreview = null;
        });
      }
    });
  }

  void _onDoubleTap() {
    final position = _doubleTapPosition;
    if (position == null) return;
    final width = context.size?.width ?? 0;
    _seekBy(
      position.dx < width / 2
          ? const Duration(seconds: -10)
          : const Duration(seconds: 10),
    );
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    if (!widget.initialized || widget.duration <= Duration.zero) return;
    _controlsTimer?.cancel();
    _dragOrigin = widget.position;
    _dragDistance = 0;
    _dragPreview = null;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final origin = _dragOrigin;
    if (origin == null) return;
    _dragDistance += details.primaryDelta ?? 0;
    if (_dragDistance.abs() < widget.swipeSeekThreshold) return;

    final width = context.size?.width ?? 1;
    final deltaMilliseconds = (_dragDistance / width * 180000).round();
    final preview = _clampPosition(
      origin + Duration(milliseconds: deltaMilliseconds),
    );
    setState(() {
      _dragPreview = preview;
      _seekOverlay = _formatDuration(preview);
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final preview = _dragPreview;
    final shouldSeek =
        _dragDistance.abs() >= widget.swipeSeekThreshold && preview != null;
    _dragOrigin = null;
    _dragDistance = 0;
    if (shouldSeek) {
      widget.onSeek(preview);
      _showSeekOverlay(_formatDuration(preview), preview: preview);
    } else {
      setState(() {
        _dragPreview = null;
        _seekOverlay = null;
      });
    }
    _recordInteraction();
  }

  Future<void> _showSettings() async {
    _recordInteraction();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111827),
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: AppSpacing.medium),
          children: [
            const _SheetHeading('Playback speed'),
            Wrap(
              spacing: AppSpacing.small,
              runSpacing: AppSpacing.small,
              children: _speeds
                  .map(
                    (speed) => ChoiceChip(
                      key: ValueKey(
                        '${widget.keyPrefix}-speed-${_speedLabel(speed)}',
                      ),
                      label: Text('${_speedLabel(speed)}x'),
                      selected: widget.playbackSpeed == speed,
                      onSelected: (_) {
                        widget.onPlaybackSpeedChanged(speed);
                        Navigator.pop(sheetContext);
                      },
                    ),
                  )
                  .toList(),
            ),
            if (widget.qualityOptions.isNotEmpty) ...[
              const _SheetHeading('Quality'),
              Wrap(
                spacing: AppSpacing.small,
                runSpacing: AppSpacing.small,
                children: widget.qualityOptions
                    .map(
                      (option) => ChoiceChip(
                        key: ValueKey(
                          '${widget.keyPrefix}-quality-${option.id.toLowerCase()}',
                        ),
                        label: Text(option.label),
                        selected: option.id == widget.selectedQualityId,
                        onSelected: (_) {
                          widget.onQualitySelected?.call(option.id);
                          Navigator.pop(sheetContext);
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
            const _SheetHeading('Display'),
            Wrap(
              spacing: AppSpacing.small,
              runSpacing: AppSpacing.small,
              children: PlayerDisplayMode.values
                  .map(
                    (mode) => ChoiceChip(
                      key: ValueKey('${widget.keyPrefix}-display-${mode.name}'),
                      label: Text(mode.label),
                      selected: _displayMode == mode,
                      onSelected: (_) {
                        setState(() => _displayMode = mode);
                        Navigator.pop(sheetContext);
                      },
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
    if (mounted) _recordInteraction();
  }

  Future<void> _showCaptions() async {
    _recordInteraction();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111827),
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: AppSpacing.medium),
          children: [
            const _SheetHeading('Subtitles and captions'),
            ListTile(
              key: ValueKey('${widget.keyPrefix}-captions-off'),
              leading: Icon(
                widget.selectedSubtitleId == null
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
              ),
              title: const Text('Off'),
              onTap: () {
                widget.onSubtitleSelected?.call(null);
                Navigator.pop(sheetContext);
              },
            ),
            if (widget.subtitleTracks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.medium,
                  vertical: AppSpacing.small,
                ),
                child: Text(
                  'No captions are available for this title.',
                  style: TextStyle(color: AppColors.muted),
                ),
              )
            else
              ...widget.subtitleTracks.map(
                (track) => ListTile(
                  key: ValueKey('${widget.keyPrefix}-captions-${track.id}'),
                  leading: Icon(
                    track.id == widget.selectedSubtitleId
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                  ),
                  title: Text(track.label),
                  subtitle: track.languageCode == null
                      ? null
                      : Text(track.languageCode!),
                  onTap: () {
                    widget.onSubtitleSelected?.call(track.id);
                    Navigator.pop(sheetContext);
                  },
                ),
              ),
          ],
        ),
      ),
    );
    if (mounted) _recordInteraction();
  }

  @override
  Widget build(BuildContext context) {
    final durationMilliseconds = widget.duration.inMilliseconds;
    final maximum = durationMilliseconds <= 0
        ? 1.0
        : durationMilliseconds.toDouble();
    final value = widget.position.inMilliseconds
        .clamp(0, maximum.toInt())
        .toDouble();
    final videoAspectRatio = widget.aspectRatio > 0
        ? widget.aspectRatio
        : 16 / 9;

    return ColoredBox(
      color: Colors.black,
      child: GestureDetector(
        key: ValueKey('${widget.keyPrefix}-gesture-surface'),
        behavior: HitTestBehavior.opaque,
        onTap: _toggleControls,
        onDoubleTapDown: (details) =>
            _doubleTapPosition = details.localPosition,
        onDoubleTap: _onDoubleTap,
        onHorizontalDragStart: _onHorizontalDragStart,
        onHorizontalDragUpdate: _onHorizontalDragUpdate,
        onHorizontalDragEnd: _onHorizontalDragEnd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.initialized && widget.video != null)
              _PlayerVideoViewport(
                key: ValueKey('${widget.keyPrefix}-video-${_displayMode.name}'),
                video: widget.video!,
                sourceAspectRatio: videoAspectRatio,
                displayMode: _displayMode,
              ),
            if (widget.starting || !widget.initialized)
              Center(
                child: CircularProgressIndicator(
                  key: ValueKey('${widget.keyPrefix}-loading'),
                  color: AppColors.brandBlue,
                ),
              ),
            if (widget.buffering && widget.initialized)
              Center(
                child: CircularProgressIndicator(
                  key: ValueKey('${widget.keyPrefix}-buffering'),
                  color: Colors.white,
                ),
              ),
            if (_seekOverlay != null)
              Center(
                child: DecoratedBox(
                  key: ValueKey('${widget.keyPrefix}-seek-overlay'),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.medium,
                      vertical: AppSpacing.small,
                    ),
                    child: Text(
                      _seekOverlay!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            AnimatedOpacity(
              key: ValueKey('${widget.keyPrefix}-controls'),
              opacity: _controlsVisible && widget.initialized ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: IgnorePointer(
                ignoring: !_controlsVisible || !widget.initialized,
                child: _ControlLayer(
                  keyPrefix: widget.keyPrefix,
                  title: widget.title,
                  playing: widget.playing,
                  completed: _completed,
                  position: _dragPreview ?? widget.position,
                  duration: widget.duration,
                  minimum: 0,
                  maximum: maximum,
                  value: value,
                  onBack: widget.onBack,
                  onPlayPause: _completed
                      ? widget.onReplay ?? widget.onPlayPause
                      : widget.onPlayPause,
                  onSeekBackward: () => _seekBy(const Duration(seconds: -10)),
                  onSeekForward: () => _seekBy(const Duration(seconds: 10)),
                  onSeek: (next) {
                    widget.onSeek(Duration(milliseconds: next.round()));
                    _recordInteraction();
                  },
                  onSettings: _showSettings,
                  onCaptions: _showCaptions,
                  onInteraction: _recordInteraction,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    _seekOverlayTimer?.cancel();
    super.dispose();
  }
}

class _PlayerVideoViewport extends StatelessWidget {
  const _PlayerVideoViewport({
    required this.video,
    required this.sourceAspectRatio,
    required this.displayMode,
    super.key,
  });

  final Widget video;
  final double sourceAspectRatio;
  final PlayerDisplayMode displayMode;

  @override
  Widget build(BuildContext context) {
    final source = SizedBox(
      width: sourceAspectRatio * 1000,
      height: 1000,
      child: video,
    );
    return switch (displayMode) {
      PlayerDisplayMode.fit => FittedBox(fit: BoxFit.contain, child: source),
      PlayerDisplayMode.fill => ClipRect(
        child: FittedBox(fit: BoxFit.cover, child: source),
      ),
      PlayerDisplayMode.original => Center(
        child: AspectRatio(aspectRatio: sourceAspectRatio, child: video),
      ),
      PlayerDisplayMode.widescreen => _FixedAspectVideoViewport(
        aspectRatio: 16 / 9,
        source: source,
      ),
      PlayerDisplayMode.standard => _FixedAspectVideoViewport(
        aspectRatio: 4 / 3,
        source: source,
      ),
    };
  }
}

class _FixedAspectVideoViewport extends StatelessWidget {
  const _FixedAspectVideoViewport({
    required this.aspectRatio,
    required this.source,
  });

  final double aspectRatio;
  final Widget source;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: aspectRatio,
      child: FittedBox(fit: BoxFit.contain, child: source),
    ),
  );
}

class _ControlLayer extends StatelessWidget {
  const _ControlLayer({
    required this.keyPrefix,
    required this.title,
    required this.playing,
    required this.completed,
    required this.position,
    required this.duration,
    required this.minimum,
    required this.maximum,
    required this.value,
    required this.onBack,
    required this.onPlayPause,
    required this.onSeekBackward,
    required this.onSeekForward,
    required this.onSeek,
    required this.onSettings,
    required this.onCaptions,
    required this.onInteraction,
  });

  final String keyPrefix;
  final String title;
  final bool playing;
  final bool completed;
  final Duration position;
  final Duration duration;
  final double minimum;
  final double maximum;
  final double value;
  final VoidCallback onBack;
  final VoidCallback onPlayPause;
  final VoidCallback onSeekBackward;
  final VoidCallback onSeekForward;
  final ValueChanged<double> onSeek;
  final VoidCallback onSettings;
  final VoidCallback onCaptions;
  final VoidCallback onInteraction;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xC9000000), Colors.transparent, Color(0xE6000000)],
        stops: [0, 0.48, 1],
      ),
    ),
    child: SafeArea(
      minimum: const EdgeInsets.all(AppSpacing.small),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                key: ValueKey('$keyPrefix-back'),
                tooltip: 'Back',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: AppSpacing.extraSmall),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('$keyPrefix-captions'),
                tooltip: 'Subtitles and captions',
                onPressed: onCaptions,
                icon: const Icon(Icons.closed_caption_outlined),
              ),
              IconButton(
                key: ValueKey('$keyPrefix-settings'),
                tooltip: 'Playback settings',
                onPressed: onSettings,
                icon: const Icon(Icons.settings_rounded),
              ),
            ],
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                key: ValueKey('$keyPrefix-rewind-10'),
                tooltip: 'Rewind 10 seconds',
                onPressed: () {
                  onInteraction();
                  onSeekBackward();
                },
                iconSize: 34,
                icon: const Icon(Icons.replay_10_rounded),
              ),
              const SizedBox(width: AppSpacing.large),
              IconButton.filled(
                key: ValueKey('$keyPrefix-play-pause'),
                tooltip: completed
                    ? 'Replay'
                    : playing
                    ? 'Pause'
                    : 'Play',
                onPressed: () {
                  onInteraction();
                  onPlayPause();
                },
                iconSize: 38,
                padding: const EdgeInsets.all(AppSpacing.medium),
                icon: Icon(
                  completed
                      ? Icons.replay_rounded
                      : playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
              const SizedBox(width: AppSpacing.large),
              IconButton(
                key: ValueKey('$keyPrefix-forward-10'),
                tooltip: 'Forward 10 seconds',
                onPressed: () {
                  onInteraction();
                  onSeekForward();
                },
                iconSize: 34,
                icon: const Icon(Icons.forward_10_rounded),
              ),
            ],
          ),
          const Spacer(),
          Slider(
            key: ValueKey('$keyPrefix-seek'),
            min: minimum,
            max: maximum,
            value: value,
            onChangeStart: (_) => onInteraction(),
            onChanged: onSeek,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${_formatDuration(position)} / ${_formatDuration(duration)}',
              key: ValueKey('$keyPrefix-time'),
              style: const TextStyle(
                color: Colors.white,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SheetHeading extends StatelessWidget {
  const _SheetHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.medium,
      AppSpacing.small,
      AppSpacing.medium,
      AppSpacing.small,
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

String _formatDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '${value.inMinutes}:$seconds';
}

String _speedLabel(double speed) => speed == speed.roundToDouble()
    ? speed.toInt().toString()
    : speed.toString();
