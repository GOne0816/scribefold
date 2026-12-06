import 'dart:convert';

import '../../images/domain/note_image.dart';

/// Public envelope only. Passwords, original photo IDs and all content stay
/// inside AES-GCM; an optional visible card name joins layout/status metadata.
class SealedNote {
  static const maxPayloadBytes = 600000;
  final String salt, payload;
  final int version;
  final bool googleRecovery;
  final List<NoteImage> images;
  final String? label;
  const SealedNote({
    this.version = 1,
    this.googleRecovery = false,
    required this.salt,
    required this.payload,
    this.images = const [],
    this.label,
  });
  Map<String, dynamic> toJson() => {
    'version': version,
    'kdf': version == 1 ? 'pbkdf2-sha256' : 'random-256',
    'iterations': version == 1 ? 600000 : 0,
    if (googleRecovery) 'recovery': 'google',
    'salt': salt,
    'payload': payload,
    'images': images.map((i) => i.toJson()).toList(),
    if (label != null) 'label': label,
  };

  /// Bound public names without cutting a UTF-16 surrogate pair.
  static String cardLabel(String title) {
    final text = title.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return 'Untitled note';
    var end = text.length.clamp(0, 120);
    if (end < text.length &&
        text.codeUnitAt(end - 1) >= 0xd800 &&
        text.codeUnitAt(end - 1) <= 0xdbff) {
      end--;
    }
    return text.substring(0, end);
  }

  SealedNote withLabel(String? title) => SealedNote(
    version: version,
    googleRecovery: googleRecovery,
    salt: salt,
    payload: payload,
    images: images,
    label: title == null ? null : cardLabel(title),
  );
  factory SealedNote.fromJson(Map<String, dynamic> data) {
    final legacy =
        data['version'] == 1 &&
        data['kdf'] == 'pbkdf2-sha256' &&
        data['iterations'] == 600000;
    final random =
        data['version'] == 2 &&
        data['kdf'] == 'random-256' &&
        data['iterations'] == 0 &&
        data['recovery'] == 'google';
    final label = data['label'];
    if ((label != null &&
            (label is! String || label.isEmpty || label.length > 120)) ||
        (!legacy && !random) ||
        (data['recovery'] != null && data['recovery'] != 'google') ||
        data['salt'] is! String ||
        data['payload'] is! String ||
        data['images'] is! List) {
      throw const FormatException('Unsupported encrypted note.');
    }
    final salt = data['salt'] as String, payload = data['payload'] as String;
    if (salt.length != 24 ||
        base64Decode(salt).length != 16 ||
        payload.length > 800000 ||
        base64Decode(payload).length < 28 ||
        base64Decode(payload).length > maxPayloadBytes) {
      throw const FormatException('Invalid encrypted note.');
    }
    final images = (data['images'] as List)
        .map((i) => NoteImage.fromJson(Map<String, dynamic>.from(i as Map)))
        .toList();
    if (images.length > 200 ||
        images.any(
          (i) =>
              !i.encrypted ||
              i.width != 1 ||
              i.height != 1 ||
              i.byteLength < 28,
        )) {
      throw const FormatException('Invalid encrypted attachments.');
    }
    return SealedNote(
      version: data['version'] as int,
      googleRecovery: data['recovery'] == 'google',
      salt: salt,
      payload: payload,
      images: images,
      label: label as String?,
    );
  }
}
