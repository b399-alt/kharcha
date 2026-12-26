import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';

/// Circular avatar showing the user's photo, or their initials on the
/// primary color when no photo is set. Shared by Profile's header and
/// Dashboard's greeting row so both render the signed-in user identically.
class UserAvatar extends StatelessWidget {
  final String name;
  final String? photoBase64;
  final double size;

  const UserAvatar({
    super.key,
    required this.name,
    this.photoBase64,
    this.size = 40,
  });

  static String _initialsFor(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  static Uint8List _decodePhoto(String dataUri) {
    final commaIndex = dataUri.indexOf(',');
    final base64Part = commaIndex == -1
        ? dataUri
        : dataUri.substring(commaIndex + 1);
    return base64Decode(base64Part);
  }

  @override
  Widget build(BuildContext context) {
    final photo = photoBase64;
    final cacheSize = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: KharchaColors.primary,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: photo == null
          ? Text(
              _initialsFor(name),
              style: TextStyle(
                fontFamily: KharchaTypography.fontFamily,
                fontSize: size * 0.34,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            )
          : ClipOval(
              child: Image.memory(
                _decodePhoto(photo),
                width: size,
                height: size,
                fit: BoxFit.cover,
                cacheWidth: cacheSize,
                cacheHeight: cacheSize,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) => Text(
                  _initialsFor(name),
                  style: TextStyle(
                    fontFamily: KharchaTypography.fontFamily,
                    fontSize: size * 0.34,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
    );
  }
}
