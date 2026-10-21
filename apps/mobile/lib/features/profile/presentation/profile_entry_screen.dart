import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../discovery/application/discovery_controller.dart';
import '../application/profile_artwork_snapshot_store.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';
import 'widgets/profile_cinematic_artwork.dart';

class ProfileEntryScreen extends ConsumerStatefulWidget {
  const ProfileEntryScreen({
    required this.profile,
    required this.onSelected,
    super.key,
  });

  final ViewingProfile profile;
  final VoidCallback onSelected;

  @override
  ConsumerState<ProfileEntryScreen> createState() => _ProfileEntryScreenState();
}

class _ProfileEntryScreenState extends ConsumerState<ProfileEntryScreen>
    with SingleTickerProviderStateMixin {
  static const _nearBlack = Color(0xFF030507);

  late final AnimationController _entranceController;
  var _palette = const ProfileArtworkPalette.nearBlack();
  var _hasStartedEntrance = false;
  var _hasKeyboardFocus = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStartedEntrance) return;
    _hasStartedEntrance = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entranceController.value = 1;
    } else {
      _entranceController.forward();
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  void _updatePalette(ProfileArtworkPalette palette) {
    if (!mounted || palette == _palette) return;
    setState(() => _palette = palette);
  }

  @override
  Widget build(BuildContext context) {
    final profileEntryMovies = ref.watch(profileEntryMoviesProvider);
    final cachedArtwork = ref.watch(profileArtworkSnapshotProvider);
    ref.listen(profileEntryMoviesProvider, (previous, next) {
      final movies = next.asData?.value;
      if (movies == null || identical(previous?.asData?.value, movies)) return;
      unawaited(
        ref
            .read(profileArtworkSnapshotStoreProvider)
            .cacheTitles(
              movies,
              onSnapshotUpdated: () =>
                  ref.invalidate(profileArtworkSnapshotProvider),
            ),
      );
    });
    return Scaffold(
      backgroundColor: _nearBlack,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final canvasWidth = math.min(constraints.maxWidth, 760.0);
          // The profile belongs to the top of the coloured environment, not
          // the bottom SafeArea. This keeps it visually attached to the dome.
          // Keep a single profile at the same compact tile scale a multi-
          // profile row uses. Content artwork remains the visual hero.
          const avatarSize = 68.0;
          const domeTopFraction = 0.73;
          // The tile deliberately straddles the shallow dome: 28% of the
          // avatar stays over the lower artwork, while 72% sits in the panel.
          final profileTop =
              constraints.maxHeight * domeTopFraction - avatarSize * 0.28;
          final lowerContentHeight = MediaQuery.textScalerOf(
            context,
          ).scale(avatarSize + 122);
          final contentHeight = math.max(
            constraints.maxHeight,
            profileTop +
                lowerContentHeight +
                MediaQuery.paddingOf(context).bottom,
          );

          return Center(
            child: SizedBox(
              width: canvasWidth,
              child: SingleChildScrollView(
                child: SizedBox(
                  key: const ValueKey('profile-entry-cinematic-layout'),
                  height: contentHeight,
                  child: AnimatedBuilder(
                    animation: _entranceController,
                    builder: (context, _) {
                      final eased = Curves.easeOutCubic.transform(
                        _entranceController.value,
                      );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedContainer(
                            key: const ValueKey('profile-entry-hero-fallback'),
                            duration: const Duration(milliseconds: 1100),
                            curve: Curves.easeInOutCubic,
                            color: _palette.panelColor,
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 0,
                            bottom: 0,
                            child: Opacity(
                              opacity: eased,
                              child: Transform.translate(
                                offset: Offset(0, 12 * (1 - eased)),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ProfileArtworkStage(
                                      titles:
                                          profileEntryMovies.asData?.value ??
                                          const [],
                                      cachedSnapshots:
                                          cachedArtwork.asData?.value ??
                                          const [],
                                      onPaletteChanged: _updatePalette,
                                      onPaletteResolved: (value) {
                                        unawaited(
                                          ref
                                              .read(
                                                profileArtworkSnapshotStoreProvider,
                                              )
                                              .savePalette(
                                                value.titleId,
                                                ambientColor:
                                                    value.palette.ambientColor,
                                                panelColor:
                                                    value.palette.panelColor,
                                              ),
                                        );
                                      },
                                      isLoading: profileEntryMovies.isLoading,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 24,
                            right: 24,
                            top: profileTop,
                            child: Opacity(
                              opacity: eased,
                              child: Center(
                                child: _ProfileEntryAction(
                                  profile: widget.profile,
                                  avatarSize: avatarSize,
                                  focused: _hasKeyboardFocus,
                                  onFocusChanged: (value) =>
                                      setState(() => _hasKeyboardFocus = value),
                                  onSelected: widget.onSelected,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfileEntryAction extends StatelessWidget {
  const _ProfileEntryAction({
    required this.profile,
    required this.avatarSize,
    required this.focused,
    required this.onFocusChanged,
    required this.onSelected,
  });

  final ViewingProfile profile;
  final double avatarSize;
  final bool focused;
  final ValueChanged<bool> onFocusChanged;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    container: true,
    excludeSemantics: true,
    label: 'Continue as ${profile.name}',
    hint: 'Opens the selected viewing profile',
    child: FocusableActionDetector(
      onShowFocusHighlight: onFocusChanged,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onSelected();
            return null;
          },
        ),
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: focused ? AppColors.brandBlue : Colors.transparent,
            width: 3,
          ),
          boxShadow: focused
              ? [
                  BoxShadow(
                    color: AppColors.brandBlue.withValues(alpha: 0.46),
                    blurRadius: 22,
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('profile-entry-tile'),
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(25),
            onTap: onSelected,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 120, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ProfileAvatar(
                      identityKey: profile.id,
                      name: profile.name,
                      avatarRef: profile.avatarKey,
                      size: avatarSize,
                      borderColor: Colors.white.withValues(alpha: 0.16),
                      shadowColor: Colors.black.withValues(alpha: 0.30),
                      shadowBlurRadius: 14,
                      shadowOffset: const Offset(0, 5),
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        profile.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.tobyColors.primaryText,
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
