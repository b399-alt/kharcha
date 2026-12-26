import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

/// Opens the system photo picker (gallery only - no camera permission
/// requested, keeps this simple) and returns a compressed data-URI string
/// ready to send to the backend, or null if the user backed out.
Future<String?> pickAndEncodePhoto() async {
  final picker = ImagePicker();
  final file = await picker.pickImage(
    source: ImageSource.gallery,
    // Small + compressed on purpose - this ends up base64-encoded and
    // stored directly on the user document (see server/models/User.js),
    // not in separate file storage, so it needs to stay small.
    maxWidth: 600,
    maxHeight: 600,
    imageQuality: 85,
  );
  if (file == null) return null;

  final original = await file.readAsBytes();
  const useWebp = !kIsWeb;
  final bytes = await FlutterImageCompress.compressWithList(
    original,
    minWidth: 300,
    minHeight: 300,
    quality: 78,
    format: useWebp ? CompressFormat.webp : CompressFormat.jpeg,
  );
  const mime = useWebp ? 'image/webp' : 'image/jpeg';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}
