import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';
import 'widgets/profile_cinematic_artwork.dart';

class ProfileEntryScreen extends StatefulWidget {
  const ProfileEntryScreen({
    required this.profile,
    required this.onSelected,
    super.key,
  });

  final ViewingProfile profile;
  final VoidCallback onSelected;

  @override
  State<ProfileEntryScreen> createState() => _ProfileEntryScreenState();
}

class _ProfileEntryScreenState extends State<ProfileEntryScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tobyColors.pageBackground,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth > 700;
            final canvasWidth = math.min(constraints.maxWidth, 760.0);
            final heroHeight = (constraints.maxHeight * (wide ? 0.64 : 0.62))
                .clamp(350.0, 610.0);
            final panelTop = heroHeight - 34;
            final lowerContentHeight = MediaQuery.textScalerOf(
              context,
            ).scale(250);
            final contentHeight = math.max(
              constraints.maxHeight,
              panelTop + lowerContentHeight.clamp(300.0, 430.0),
            );
            final artworkSize = math.min(
              wide ? 390.0 : constraints.maxWidth * 0.76,
              heroHeight * 0.64,
            );
            final avatarSize = (canvasWidth * 0.27).clamp(104.0, 138.0);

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
                            const _CinematicBackdrop(),
                            Positioned(
                              top: 10,
                              left: 0,
                              right: 0,
                              child: Opacity(
                                opacity: eased,
                                child: const Align(
                                  alignment: Alignment.topCenter,
                                  child: TobyWordmark(
                                    width: 104,
                                    alignment: Alignment.center,
                                    color: Color(0xFF20AFFF),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              top: heroHeight * 0.1,
                              height: heroHeight * 0.7,
                              child: Opacity(
                                opacity: eased,
                                child: Transform.translate(
                                  offset: Offset(0, 18 * (1 - eased)),
                                  child: Transform.scale(
                                    scale: 0.94 + (0.06 * eased),
                                    child: Center(
                                      child: ProfileCinematicArtwork(
                                        size: artworkSize,
                                        glowStrength: 1.15,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              top: panelTop,
                              bottom: 0,
                              child: Transform.translate(
                                offset: Offset(0, 28 * (1 - eased)),
                                child: ClipPath(
                                  clipper: const _ProfilePanelClipper(),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          context.tobyColors.layeredSurface,
                                          context.tobyColors.pageBackground,
                                          context.tobyColors.pageBackground,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 24,
                              right: 24,
                              top: panelTop + 68,
                              child: Opacity(
                                opacity: eased,
                                child: Center(
                                  child: _ProfileEntryAction(
                                    profile: widget.profile,
                                    avatarSize: avatarSize,
                                    focused: _hasKeyboardFocus,
                                    onFocusChanged: (value) => setState(
                                      () => _hasKeyboardFocus = value,
                                    ),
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
              constraints: const BoxConstraints(minWidth: 180, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ProfileAvatar(
                      identityKey: profile.id,
                      name: profile.name,
                      avatarRef: profile.avatarKey,
                      size: avatarSize,
                    ),
                    const SizedBox(height: 15),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 250),
                      child: Text(
                        profile.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.tobyColors.primaryText,
                          fontSize: 18,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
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

class _CinematicBackdrop extends StatelessWidget {
  const _CinematicBackdrop();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('profile-entry-hero-fallback'),
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0, -0.34),
        radius: 0.94,
        colors: [
          Color.alphaBlend(
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.18),
            context.tobyColors.pageBackground,
          ),
          context.tobyColors.pageBackground,
          context.tobyColors.pageBackground,
        ],
        stops: const [0, 0.54, 1],
      ),
    ),
  );
}

class _ProfilePanelClipper extends CustomClipper<Path> {
  const _ProfilePanelClipper();

  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 52)
    ..quadraticBezierTo(size.width / 2, -8, size.width, 52)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(covariant _ProfilePanelClipper oldClipper) => false;
}
