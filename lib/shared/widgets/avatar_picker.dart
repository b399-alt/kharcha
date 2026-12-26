import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../core/constants/colors.dart';
import '../utils/photo_picker.dart';

/// A tappable circular avatar that opens the photo picker and reports the
/// result via [onChanged]. Used on both SignUpScreen and EditProfileScreen
/// so the "pick, compress, encode" behavior only lives in one place.
class AvatarPicker extends StatelessWidget {
  final String? photoBase64;
  final ValueChanged<String?> onChanged;
  final double size;

  const AvatarPicker({
    super.key,
    required this.photoBase64,
    required this.onChanged,
    this.size = 88,
  });

  Future<void> _pick() async {
    final result = await pickAndEncodePhoto();
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final cacheSize = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return GestureDetector(
      onTap: _pick,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: KharchaColors.surface,
            ),
            child: photoBase64 == null
                ? Icon(
                    FeatherIcons.user,
                    size: size * 0.4,
                    color: KharchaColors.textMuted,
                  )
                : ClipOval(
                    child: Image.memory(
                      _decodeDataUri(photoBase64!),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      cacheWidth: cacheSize,
                      cacheHeight: cacheSize,
                      gaplessPlayback: true,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        FeatherIcons.user,
                        size: size * 0.4,
                        color: KharchaColors.textMuted,
                      ),
                    ),
                  ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: KharchaColors.primary,
                border: Border.all(color: KharchaColors.background, width: 2),
              ),
              child: const Icon(
                FeatherIcons.camera,
                size: 13,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Uint8List _decodeDataUri(String dataUri) {
  final commaIndex = dataUri.indexOf(',');
  final base64Part = commaIndex == -1
      ? dataUri
      : dataUri.substring(commaIndex + 1);
  return base64Decode(base64Part);
}
