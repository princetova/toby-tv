import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/branding/toby_wordmark.dart';
import '../../catalogue/application/catalogue_controller.dart';
import '../../catalogue/domain/catalogue_models.dart';
import '../../catalogue/presentation/widgets/catalogue_artwork.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';

class ProfileEntryScreen extends ConsumerWidget {
  const ProfileEntryScreen({
    required this.profile,
    required this.onSelected,
    super.key,
  });

  final ViewingProfile profile;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final featuredBackdrop = _featuredBackdrop(
      ref.watch(catalogueControllerProvider).value?.items,
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final heroHeight = (constraints.maxHeight * 0.67).clamp(
              380.0,
              650.0,
            );
            final panelTop = heroHeight - 44;
            final contentHeight = math.max(
              constraints.maxHeight,
              panelTop + 330 + MediaQuery.paddingOf(context).bottom,
            );
            final avatarSize = (constraints.maxWidth * 0.32).clamp(
              108.0,
              142.0,
            );

            return SingleChildScrollView(
              child: SizedBox(
                key: const ValueKey('profile-entry-cinematic-layout'),
                height: contentHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: heroHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CatalogueArtwork(
                            reference: featuredBackdrop,
                            variant: CatalogueArtworkVariant.backdrop,
                            fallback: const _ProfileHeroFallback(),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xB8000000),
                                  Color(0x12000000),
                                  Color(0x42000000),
                                  Colors.black,
                                ],
                                stops: [0, 0.2, 0.72, 1],
                              ),
                            ),
                          ),
                          Align(
                            alignment: const Alignment(0, 0.82),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const TobyWordmark(width: 132),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: panelTop,
                      bottom: 0,
                      child: ClipPath(
                        clipper: const _ProfilePanelClipper(),
                        child: const ColoredBox(color: Color(0xFF18161B)),
                      ),
                    ),
                    Positioned(
                      left: 24,
                      right: 24,
                      top: panelTop + 72,
                      child: Center(
                        child: Semantics(
                          button: true,
                          label: 'Continue as ${profile.name}',
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: const ValueKey('profile-entry-tile'),
                              borderRadius: BorderRadius.circular(24),
                              onTap: onSelected,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ProfileAvatar(
                                      name: profile.name,
                                      avatarRef: profile.avatarKey,
                                      size: avatarSize,
                                    ),
                                    const SizedBox(height: 14),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 230,
                                      ),
                                      child: Text(
                                        profile.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 17,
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
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

String? _featuredBackdrop(List<CatalogueTitle>? titles) {
  if (titles == null) return null;
  for (final title in titles) {
    if (resolvedHttpsArtworkUri(title.backdropRef) != null) {
      return title.backdropRef;
    }
  }
  return null;
}

class _ProfileHeroFallback extends StatelessWidget {
  const _ProfileHeroFallback();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    key: ValueKey('profile-entry-hero-fallback'),
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0.15, -0.2),
        radius: 1.08,
        colors: [Color(0xFF10275C), Color(0xFF090B18), Colors.black],
        stops: [0, 0.54, 1],
      ),
    ),
  );
}

class _ProfilePanelClipper extends CustomClipper<Path> {
  const _ProfilePanelClipper();

  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 48)
    ..quadraticBezierTo(size.width / 2, -8, size.width, 48)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(covariant _ProfilePanelClipper oldClipper) => false;
}
