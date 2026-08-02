import 'dart:convert';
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
    maxWidth: 300,
    maxHeight: 300,
    imageQuality: 70,
  );
  if (file == null) return null;

  final bytes = await file.readAsBytes();
  final ext = file.path.split('.').last.toLowerCase();
  final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}
