import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../product/application/local_preferences.dart';
import '../application/subtitle_style_controller.dart';
import '../domain/subtitle_track.dart';

export '../domain/subtitle_track.dart';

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

enum PlayerDisplayMode {
  fit('Fit'),
  fill('Fill'),
  original('Original / Auto'),
  widescreen('16:9'),
  standard('4:3');

  const PlayerDisplayMode(this.label);

  final String label;
}

enum _PlayerSettingsDestination {
  speed,
  quality,
  subtitles,
  display,
  subtitleStyle,
}

class StreamingPlayerChrome extends StatefulWidget {
  const StreamingPlayerChrome({
    required this.keyPrefix,
    required this.title,
    this.subtitle,
    required this.video,
    required this.initialized,
    required this.playing,
    required this.buffering,
    required this.starting,
    required this.position,
    required this.duration,
    required this.aspectRatio,
    required this.mediaAssetId,
    required this.captionText,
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
    this.subtitleStyleStore,
    this.topBarAction,
    this.ambientAccent = AppColors.brandBlue,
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
  final String? subtitle;
  final Widget? video;
  final bool initialized;
  final bool playing;
  final bool buffering;
  final bool starting;
  final Duration position;
  final Duration duration;
  final double aspectRatio;
  final String mediaAssetId;
  final String captionText;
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
  final LocalPreferenceStore? subtitleStyleStore;
  final Widget? topBarAction;
  final Color ambientAccent;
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
  var _panelOpen = false;
  late SubtitleStyleController _subtitleStyleController;

  bool get _completed =>
      widget.duration > Duration.zero &&
      widget.position.inMilliseconds / widget.duration.inMilliseconds >= 0.9;

  List<PlayerSubtitleTrack> get _availableSubtitleTracks =>
      subtitleTracksForMediaAsset(widget.subtitleTracks, widget.mediaAssetId);

  PlayerSubtitleTrack? get _selectedSubtitleTrack {
    final selectedId = widget.selectedSubtitleId;
    if (selectedId == null) return null;
    for (final track in _availableSubtitleTracks) {
      if (track.id == selectedId) return track;
    }
    return null;
  }

  PlayerQualityOption? get _selectedQualityOption {
    final selectedId = widget.selectedQualityId;
    for (final option in widget.qualityOptions) {
      if (option.id == selectedId) return option;
    }
    return null;
  }

  String get _selectedQualityLabel {
    final selected = _selectedQualityOption;
    if (selected != null) return selected.label;
    return widget.qualityOptions.isEmpty ? 'Not available' : 'Auto';
  }

  String get _selectedSubtitleLabel =>
      _selectedSubtitleTrack?.label ??
      (_availableSubtitleTracks.isEmpty ? 'Not available' : 'Off');

  @override
  void initState() {
    super.initState();
    _subtitleStyleController = SubtitleStyleController(
      widget.subtitleStyleStore ?? SharedPreferenceStore(),
    );
    unawaited(_subtitleStyleController.load());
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

  Future<T?> _showAdaptivePanel<T>({required WidgetBuilder builder}) async {
    if (_panelOpen || !mounted) return null;
    _panelOpen = true;
    _controlsTimer?.cancel();
    if (!_controlsVisible) setState(() => _controlsVisible = true);

    final mediaQuery = MediaQuery.of(context);
    final reducedMotion = mediaQuery.disableAnimations;
    final wide = mediaQuery.size.width >= 700;
    try {
      if (wide) {
        return await showDialog<T>(
          context: context,
          barrierColor: Colors.black54,
          animationStyle: reducedMotion ? AnimationStyle.noAnimation : null,
          builder: (dialogContext) => SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.medium),
                child: Material(
                  key: ValueKey('${widget.keyPrefix}-adaptive-panel'),
                  color: const Color(0xFF111827),
                  elevation: 12,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(18),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 390,
                      maxHeight: mediaQuery.size.height * 0.82,
                    ),
                    child: builder(dialogContext),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      return await showModalBottomSheet<T>(
        context: context,
        backgroundColor: const Color(0xFF111827),
        barrierColor: Colors.black54,
        showDragHandle: true,
        isScrollControlled: true,
        sheetAnimationStyle: reducedMotion ? AnimationStyle.noAnimation : null,
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.78),
        builder: (sheetContext) => SafeArea(
          top: false,
          child: KeyedSubtree(
            key: ValueKey('${widget.keyPrefix}-adaptive-panel'),
            child: builder(sheetContext),
          ),
        ),
      );
    } finally {
      _panelOpen = false;
      if (mounted) _recordInteraction();
    }
  }

  Future<void> _showSettings() async {
    final destination = await _showAdaptivePanel<_PlayerSettingsDestination>(
      builder: (panelContext) => ListView(
        key: ValueKey('${widget.keyPrefix}-settings-panel'),
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: AppSpacing.small),
        children: [
          const _SheetHeading('Playback settings'),
          _SettingsNavigationTile(
            key: ValueKey('${widget.keyPrefix}-settings-speed'),
            icon: Icons.speed_rounded,
            label: 'Speed',
            value: '${_speedLabel(widget.playbackSpeed)}x',
            onTap: () =>
                Navigator.pop(panelContext, _PlayerSettingsDestination.speed),
          ),
          _SettingsNavigationTile(
            key: ValueKey('${widget.keyPrefix}-settings-quality'),
            icon: Icons.high_quality_outlined,
            label: 'Quality',
            value: _selectedQualityLabel,
            enabled: widget.qualityOptions.isNotEmpty,
            onTap: () =>
                Navigator.pop(panelContext, _PlayerSettingsDestination.quality),
          ),
          _SettingsNavigationTile(
            key: ValueKey('${widget.keyPrefix}-settings-subtitles'),
            icon: Icons.closed_caption_outlined,
            label: 'Subtitles',
            value: _selectedSubtitleLabel,
            onTap: () => Navigator.pop(
              panelContext,
              _PlayerSettingsDestination.subtitles,
            ),
          ),
          const Divider(height: 1),
          _SettingsNavigationTile(
            key: ValueKey('${widget.keyPrefix}-settings-display'),
            icon: Icons.aspect_ratio_rounded,
            label: 'Display',
            value: _displayMode.label,
            onTap: () =>
                Navigator.pop(panelContext, _PlayerSettingsDestination.display),
          ),
          AnimatedBuilder(
            animation: _subtitleStyleController,
            builder: (context, _) => _SettingsNavigationTile(
              key: ValueKey('${widget.keyPrefix}-subtitle-style'),
              icon: Icons.subtitles_outlined,
              label: 'Subtitle appearance',
              value:
                  '${_subtitleStyleController.value.textColor.label} • '
                  '${_subtitleStyleController.value.textSize.label}',
              onTap: () => Navigator.pop(
                panelContext,
                _PlayerSettingsDestination.subtitleStyle,
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || destination == null) return;
    switch (destination) {
      case _PlayerSettingsDestination.speed:
        await _showSpeedSettings();
        return;
      case _PlayerSettingsDestination.quality:
        await _showQualitySettings();
        return;
      case _PlayerSettingsDestination.subtitles:
        await _showCaptions();
        return;
      case _PlayerSettingsDestination.display:
        await _showDisplaySettings();
        return;
      case _PlayerSettingsDestination.subtitleStyle:
        await _showSubtitleStyle();
        return;
    }
  }

  Future<void> _showSpeedSettings() async {
    var selectionHandled = false;
    await _showAdaptivePanel<void>(
      builder: (panelContext) => _OptionPanel<double>(
        title: 'Speed',
        values: _speeds,
        selected: widget.playbackSpeed,
        keyFor: (speed) =>
            ValueKey('${widget.keyPrefix}-speed-${_speedLabel(speed)}'),
        labelFor: (speed) => '${_speedLabel(speed)}x',
        onSelected: (speed) {
          if (selectionHandled) return;
          selectionHandled = true;
          widget.onPlaybackSpeedChanged(speed);
          Navigator.pop(panelContext);
        },
      ),
    );
  }

  Future<void> _showQualitySettings() async {
    if (widget.qualityOptions.isEmpty) return;
    var selectionHandled = false;
    await _showAdaptivePanel<void>(
      builder: (panelContext) => _OptionPanel<PlayerQualityOption>(
        title: 'Quality',
        values: widget.qualityOptions,
        selected: _selectedQualityOption,
        keyFor: (option) =>
            ValueKey('${widget.keyPrefix}-quality-${option.id.toLowerCase()}'),
        labelFor: (option) => option.label,
        onSelected: (option) {
          if (selectionHandled) return;
          selectionHandled = true;
          widget.onQualitySelected?.call(option.id);
          Navigator.pop(panelContext);
        },
      ),
    );
  }

  Future<void> _showDisplaySettings() async {
    var selectionHandled = false;
    await _showAdaptivePanel<void>(
      builder: (panelContext) => _OptionPanel<PlayerDisplayMode>(
        title: 'Display',
        values: PlayerDisplayMode.values,
        selected: _displayMode,
        keyFor: (mode) => ValueKey('${widget.keyPrefix}-display-${mode.name}'),
        labelFor: (mode) => mode.label,
        onSelected: (mode) {
          if (selectionHandled) return;
          selectionHandled = true;
          setState(() => _displayMode = mode);
          Navigator.pop(panelContext);
        },
      ),
    );
  }

  Future<void> _showSubtitleStyle() async {
    await _showAdaptivePanel<void>(
      builder: (panelContext) => AnimatedBuilder(
        animation: _subtitleStyleController,
        builder: (context, _) {
          final style = _subtitleStyleController.value;
          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: AppSpacing.medium),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _SheetHeading('Subtitle Style'),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.medium,
                    vertical: AppSpacing.small,
                  ),
                  child: AspectRatio(
                    aspectRatio: 16 / 5,
                    child: ColoredBox(
                      color: Colors.black,
                      child: SubtitleCaption(
                        key: ValueKey(
                          '${widget.keyPrefix}-subtitle-style-preview',
                        ),
                        text: 'This is how your subtitles will look.',
                        style: style,
                        bottomPadding: AppSpacing.medium,
                      ),
                    ),
                  ),
                ),
                const _SheetHeading('Text color'),
                _SubtitleChoiceRow<SubtitleTextColor>(
                  keyPrefix: '${widget.keyPrefix}-subtitle-color',
                  values: SubtitleTextColor.values,
                  selected: style.textColor,
                  label: (value) => value.label,
                  onSelected: (value) =>
                      unawaited(_subtitleStyleController.setTextColor(value)),
                ),
                const _SheetHeading('Text size'),
                _SubtitleChoiceRow<SubtitleTextSize>(
                  keyPrefix: '${widget.keyPrefix}-subtitle-size',
                  values: SubtitleTextSize.values,
                  selected: style.textSize,
                  label: (value) => value.label,
                  onSelected: (value) =>
                      unawaited(_subtitleStyleController.setTextSize(value)),
                ),
                const _SheetHeading('Background opacity'),
                _SubtitleChoiceRow<SubtitleBackgroundOpacity>(
                  keyPrefix: '${widget.keyPrefix}-subtitle-background',
                  values: SubtitleBackgroundOpacity.values,
                  selected: style.backgroundOpacity,
                  label: (value) => value.label,
                  onSelected: (value) => unawaited(
                    _subtitleStyleController.setBackgroundOpacity(value),
                  ),
                ),
                const _SheetHeading('Drop shadow'),
                _SubtitleChoiceRow<SubtitleShadow>(
                  keyPrefix: '${widget.keyPrefix}-subtitle-shadow',
                  values: SubtitleShadow.values,
                  selected: style.shadow,
                  label: (value) => value.label,
                  onSelected: (value) =>
                      unawaited(_subtitleStyleController.setShadow(value)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.medium,
                    AppSpacing.small,
                    AppSpacing.medium,
                    0,
                  ),
                  child: OutlinedButton.icon(
                    key: ValueKey('${widget.keyPrefix}-subtitle-style-reset'),
                    onPressed: () =>
                        unawaited(_subtitleStyleController.reset()),
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('Reset to default'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCaptions() async {
    final tracks = _availableSubtitleTracks;
    final selectedTrack = _selectedSubtitleTrack;
    var selectionHandled = false;
    await _showAdaptivePanel<void>(
      builder: (panelContext) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: AppSpacing.medium),
        children: [
          const _SheetHeading('Subtitles and captions'),
          Semantics(
            selected: selectedTrack == null,
            button: true,
            child: ListTile(
              key: ValueKey('${widget.keyPrefix}-captions-off'),
              selected: selectedTrack == null,
              leading: Icon(
                selectedTrack == null
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
              ),
              title: const Text('Off'),
              onTap: () {
                if (selectionHandled) return;
                selectionHandled = true;
                widget.onSubtitleSelected?.call(null);
                Navigator.pop(panelContext);
              },
            ),
          ),
          if (tracks.isEmpty)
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
            ...tracks.map((track) {
              final isSelected = track.id == selectedTrack?.id;
              return Semantics(
                selected: isSelected,
                button: true,
                child: ListTile(
                  key: ValueKey('${widget.keyPrefix}-captions-${track.id}'),
                  selected: isSelected,
                  leading: Icon(
                    isSelected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                  ),
                  title: Text(
                    track.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    if (selectionHandled) return;
                    selectionHandled = true;
                    widget.onSubtitleSelected?.call(track.id);
                    Navigator.pop(panelContext);
                  },
                ),
              );
            }),
        ],
      ),
    );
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
              _PlayerLoadingState(keyPrefix: widget.keyPrefix),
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
            if (_selectedSubtitleTrack != null &&
                widget.captionText.trim().isNotEmpty)
              AnimatedBuilder(
                animation: _subtitleStyleController,
                builder: (context, _) => SubtitleCaption(
                  key: ValueKey('${widget.keyPrefix}-subtitle-caption'),
                  text: widget.captionText,
                  style: _subtitleStyleController.value,
                  bottomPadding: _controlsVisible ? 92 : 24,
                  textDirection:
                      _selectedSubtitleTrack!.language ==
                          SubtitleLanguage.arabic
                      ? TextDirection.rtl
                      : null,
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
                  subtitle: widget.subtitle,
                  playing: widget.playing,
                  completed: _completed,
                  position: _dragPreview ?? widget.position,
                  duration: widget.duration,
                  minimum: 0,
                  maximum: maximum,
                  value: value,
                  ambientAccent: widget.ambientAccent,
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
                  topBarAction: widget.topBarAction,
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
    _subtitleStyleController.dispose();
    super.dispose();
  }
}

class _PlayerLoadingState extends StatelessWidget {
  const _PlayerLoadingState({required this.keyPrefix});

  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: 'Starting secure playback',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xB8000000),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white24),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.medium,
            vertical: AppSpacing.small,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.brandBlue,
                ),
              ),
              SizedBox(width: AppSpacing.small),
              Flexible(
                child: Text(
                  'Starting playback',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SubtitleChoiceRow<T> extends StatelessWidget {
  const _SubtitleChoiceRow({
    required this.keyPrefix,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final String keyPrefix;
  final List<T> values;
  final T selected;
  final String Function(T value) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.medium),
    child: Wrap(
      spacing: AppSpacing.small,
      runSpacing: AppSpacing.small,
      children: values
          .map(
            (value) => ChoiceChip(
              key: ValueKey('$keyPrefix-${_enumName(value)}'),
              label: Text(label(value)),
              selected: value == selected,
              onSelected: (_) => onSelected(value),
            ),
          )
          .toList(),
    ),
  );
}

class SubtitleCaption extends StatelessWidget {
  const SubtitleCaption({
    required this.text,
    required this.style,
    required this.bottomPadding,
    this.textDirection,
    super.key,
  });

  final String text;
  final SubtitleStyleState style;
  final double bottomPadding;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final baseSize = (size.width * 0.045).clamp(20.0, 36.0);
    final fontSize = baseSize * style.textSize.scale;
    return SafeArea(
      minimum: EdgeInsets.fromLTRB(
        AppSpacing.medium,
        AppSpacing.small,
        AppSpacing.medium,
        bottomPadding,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(
              alpha: style.backgroundOpacity.opacity,
            ),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.extraSmall,
              vertical: 2,
            ),
            child: Text(
              text,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              textDirection: textDirection,
              style: TextStyle(
                color: style.textColor.color,
                fontSize: fontSize,
                height: 1.2,
                fontWeight: FontWeight.w600,
                shadows: style.shadow.shadows,
              ),
            ),
          ),
        ),
      ),
    );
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
    this.subtitle,
    required this.playing,
    required this.completed,
    required this.position,
    required this.duration,
    required this.minimum,
    required this.maximum,
    required this.value,
    required this.ambientAccent,
    required this.onBack,
    required this.onPlayPause,
    required this.onSeekBackward,
    required this.onSeekForward,
    required this.onSeek,
    required this.onSettings,
    required this.onCaptions,
    required this.onInteraction,
    this.topBarAction,
  });

  final String keyPrefix;
  final String title;
  final String? subtitle;
  final bool playing;
  final bool completed;
  final Duration position;
  final Duration duration;
  final double minimum;
  final double maximum;
  final double value;
  final Color ambientAccent;
  final VoidCallback onBack;
  final VoidCallback onPlayPause;
  final VoidCallback onSeekBackward;
  final VoidCallback onSeekForward;
  final ValueChanged<double> onSeek;
  final VoidCallback onSettings;
  final VoidCallback onCaptions;
  final VoidCallback onInteraction;
  final Widget? topBarAction;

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              ?topBarAction,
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
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: ambientAccent,
              thumbColor: ambientAccent,
              overlayColor: ambientAccent.withValues(alpha: 0.18),
            ),
            child: Slider(
              key: ValueKey('$keyPrefix-seek'),
              min: minimum,
              max: maximum,
              value: value,
              onChangeStart: (_) => onInteraction(),
              onChanged: onSeek,
            ),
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

class _SettingsNavigationTile extends StatelessWidget {
  const _SettingsNavigationTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.enabled = true,
    super.key,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Semantics(
    button: enabled,
    label: '$label, $value',
    child: ListTile(
      enabled: enabled,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: enabled ? const Icon(Icons.chevron_right_rounded) : null,
      onTap: enabled ? onTap : null,
    ),
  );
}

class _OptionPanel<T> extends StatelessWidget {
  const _OptionPanel({
    required this.title,
    required this.values,
    required this.selected,
    required this.keyFor,
    required this.labelFor,
    required this.onSelected,
  });

  final String title;
  final List<T> values;
  final T? selected;
  final Key Function(T value) keyFor;
  final String Function(T value) labelFor;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.only(bottom: AppSpacing.small),
    children: [
      _SheetHeading(title),
      ...values.map((value) {
        final isSelected = value == selected;
        return Semantics(
          selected: isSelected,
          button: true,
          child: ListTile(
            key: keyFor(value),
            selected: isSelected,
            leading: Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
            ),
            title: Text(
              labelFor(value),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => onSelected(value),
          ),
        );
      }),
    ],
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

extension on SubtitleTextColor {
  String get label => switch (this) {
    SubtitleTextColor.white => 'White',
    SubtitleTextColor.yellow => 'Yellow',
    SubtitleTextColor.cyan => 'Cyan',
    SubtitleTextColor.lightGreen => 'Light Green',
  };

  Color get color => switch (this) {
    SubtitleTextColor.white => Colors.white,
    SubtitleTextColor.yellow => const Color(0xFFFFEB3B),
    SubtitleTextColor.cyan => const Color(0xFF80DEEA),
    SubtitleTextColor.lightGreen => const Color(0xFFB9F6CA),
  };
}

extension on SubtitleTextSize {
  String get label => switch (this) {
    SubtitleTextSize.small => 'Small',
    SubtitleTextSize.medium => 'Medium',
    SubtitleTextSize.large => 'Large',
    SubtitleTextSize.extraLarge => 'Extra Large',
  };

  double get scale => switch (this) {
    SubtitleTextSize.small => 0.8,
    SubtitleTextSize.medium => 1,
    SubtitleTextSize.large => 1.25,
    SubtitleTextSize.extraLarge => 1.5,
  };
}

extension on SubtitleBackgroundOpacity {
  String get label => switch (this) {
    SubtitleBackgroundOpacity.none => '0%',
    SubtitleBackgroundOpacity.light => '25%',
    SubtitleBackgroundOpacity.medium => '50%',
    SubtitleBackgroundOpacity.strong => '75%',
    SubtitleBackgroundOpacity.solid => '100%',
  };

  double get opacity => switch (this) {
    SubtitleBackgroundOpacity.none => 0,
    SubtitleBackgroundOpacity.light => 0.25,
    SubtitleBackgroundOpacity.medium => 0.5,
    SubtitleBackgroundOpacity.strong => 0.75,
    SubtitleBackgroundOpacity.solid => 1,
  };
}

extension on SubtitleShadow {
  String get label => switch (this) {
    SubtitleShadow.off => 'Off',
    SubtitleShadow.light => 'Light',
    SubtitleShadow.medium => 'Medium',
    SubtitleShadow.strong => 'Strong',
  };

  List<Shadow> get shadows => switch (this) {
    SubtitleShadow.off => const [],
    SubtitleShadow.light => const [
      Shadow(color: Color(0x99000000), blurRadius: 2, offset: Offset(1, 1)),
    ],
    SubtitleShadow.medium => const [
      Shadow(color: Color(0xCC000000), blurRadius: 4, offset: Offset(1, 2)),
    ],
    SubtitleShadow.strong => const [
      Shadow(color: Colors.black, blurRadius: 5, offset: Offset(1, 2)),
      Shadow(color: Color(0xCC000000), blurRadius: 2, offset: Offset(-1, -1)),
    ],
  };
}

String _enumName(Object? value) => value is Enum ? value.name : '$value';

String _formatDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '${value.inMinutes}:$seconds';
}

String _speedLabel(double speed) => speed == speed.roundToDouble()
    ? speed.toInt().toString()
    : speed.toString();
