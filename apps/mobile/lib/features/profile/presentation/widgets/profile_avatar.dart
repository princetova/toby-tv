import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../design_system/tokens/app_colors.dart';

class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({
    required this.name,
    this.avatarRef,
    this.size = 132,
    this.showBorder = true,
    this.borderColor,
    this.shadowColor,
    this.shadowBlurRadius,
    this.shadowOffset = Offset.zero,
    this.identityKey,
    this.imageProvider,
    super.key,
  });

  final String name;
  final String? avatarRef;
  final double size;
  final bool showBorder;
  final Color? borderColor;
  final Color? shadowColor;
  final double? shadowBlurRadius;
  final Offset shadowOffset;
  final String? identityKey;
  @visibleForTesting
  final ImageProvider<Object> Function(Uri)? imageProvider;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  bool _hasDecodedFrame = false;

  @override
  void didUpdateWidget(ProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.identityKey ?? oldWidget.name) !=
            (widget.identityKey ?? widget.name) ||
        widget.avatarRef == null) {
      _hasDecodedFrame = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.name;
    final size = widget.size;
    final showBorder = widget.showBorder;
    final avatarRef = widget.avatarRef;
    final initial = name.trim().isEmpty
        ? 'T'
        : name.trim().characters.first.toUpperCase();
    final radius = BorderRadius.circular(size * .22);
    final avatarUri = _resolvedHttpsAvatarUri(avatarRef);
    final decodeDimension = _avatarDecodeDimension(
      size,
      MediaQuery.devicePixelRatioOf(context),
    );
    final initials = Center(
      key: const ValueKey('profile-avatar-initials'),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * .42,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return Semantics(
      image: true,
      label: '$name profile avatar',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: showBorder
              ? Border.all(
                  color:
                      widget.borderColor ??
                      context.tobyColors.subtleBorder.withValues(alpha: 0.62),
                )
              : null,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF25345F), AppColors.brandBlue, Color(0xFF0B1020)],
          ),
          boxShadow: [
            BoxShadow(
              color:
                  widget.shadowColor ??
                  AppColors.brandBlue.withValues(alpha: 0.12),
              blurRadius: widget.shadowBlurRadius ?? 16,
              offset: widget.shadowOffset,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: avatarUri == null
            ? initials
            : Image(
                image: ResizeImage(
                  widget.imageProvider?.call(avatarUri) ??
                      NetworkImage(avatarUri.toString()),
                  width: decodeDimension,
                  height: decodeDimension,
                  policy: ResizeImagePolicy.fit,
                ),
                key: ValueKey(
                  'profile-avatar-image-${widget.identityKey ?? name}',
                ),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
                gaplessPlayback: true,
                frameBuilder: (context, child, frame, synchronous) {
                  if (frame != null) _hasDecodedFrame = true;
                  // Keep a decoded same-owner frame until its replacement is ready.
                  if (_hasDecodedFrame) return child;
                  return initials;
                },
                errorBuilder: (_, _, _) {
                  _hasDecodedFrame = false;
                  return initials;
                },
              ),
      ),
    );
  }
}

Uri? _resolvedHttpsAvatarUri(String? reference) {
  final trimmed = reference?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || !uri.hasAuthority) return null;
  return uri;
}

int _avatarDecodeDimension(double logicalSize, double devicePixelRatio) {
  const maximumAvatarDimension = 512;
  final safeRatio = devicePixelRatio.isFinite && devicePixelRatio > 0
      ? devicePixelRatio
      : 1.0;
  return (logicalSize * safeRatio).ceil().clamp(1, maximumAvatarDimension);
}
