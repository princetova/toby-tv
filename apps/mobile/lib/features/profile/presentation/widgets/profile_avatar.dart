import 'package:flutter/material.dart';

import '../../../../design_system/tokens/app_colors.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    required this.name,
    this.size = 132,
    this.showBorder = true,
    super.key,
  });

  final String name;
  final double size;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty
        ? 'T'
        : name.trim().characters.first.toUpperCase();
    return Semantics(
      image: true,
      label: '$name profile avatar',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .17),
          border: showBorder ? Border.all(color: Colors.white, width: 3) : null,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF25345F), AppColors.brandBlue, Color(0xFF0B1020)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66045DAB),
              blurRadius: 28,
              spreadRadius: 2,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          initial,
          style: TextStyle(
            color: Colors.white,
            fontSize: size * .42,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
