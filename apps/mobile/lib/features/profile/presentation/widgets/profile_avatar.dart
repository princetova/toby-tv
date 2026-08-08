import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    required this.name,
    this.avatarRef,
    this.size = 132,
    this.showBorder = true,
    super.key,
  });

  final String name;
  final String? avatarRef;
  final double size;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty
        ? 'T'
        : name.trim().characters.first.toUpperCase();
    final radius = BorderRadius.circular(size * .16);
    final avatarUri = _resolvedHttpsAvatarUri(avatarRef);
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
                  color: Colors.white.withValues(alpha: 0.92),
                  width: 3,
                )
              : null,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF25345F), AppColors.brandBlue, Color(0xFF0B1020)],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.brandBlue.withValues(alpha: 0.32),
              blurRadius: 26,
              spreadRadius: 1,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: avatarUri == null
            ? initials
            : Image.network(
                avatarUri.toString(),
                key: ValueKey('profile-avatar-network-${avatarUri.toString()}'),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
                gaplessPlayback: true,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : initials,
                errorBuilder: (_, _, _) => initials,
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
