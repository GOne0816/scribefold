import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../domain/note_image.dart';

class ImageFiles {
  final Directory directory;
  ImageFiles(this.directory);
  Directory _folder(String owner) =>
      Directory('${directory.path}/images_${Uri.encodeComponent(owner)}');
  File file(String owner, NoteImage image) => File(
    '${_folder(owner).path}/${image.id}.${image.encrypted ? 'bin' : 'jpg'}',
  );
  Future<File?> existing(String owner, NoteImage image) async {
    final value = file(owner, image);
    return await value.exists() ? value : null;
  }

  Future<File> write(String owner, NoteImage image, Uint8List bytes) async {
    if (bytes.length != image.byteLength ||
        bytes.length > NoteImage.maxBytes + (image.encrypted ? 28 : 0) ||
        sha256.convert(bytes).toString() != image.id ||
        (!image.encrypted &&
            (bytes.length < 3 ||
                bytes[0] != 0xff ||
                bytes[1] != 0xd8 ||
                bytes[2] != 0xff)) ||
        (image.encrypted && bytes.length < 28)) {
      throw const FormatException('Image is incomplete or damaged.');
    }
    final target = file(owner, image);
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.${const Uuid().v4()}.tmp');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(target.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
    return target;
  }

  Future<void> copyWorkspace(String from, String to) async {
    if (from == to) return;
    final source = _folder(from);
    if (!await source.exists()) return;
    final target = _folder(to);
    await target.create(recursive: true);
    await for (final entry in source.list()) {
      final name = entry.uri.pathSegments.last;
      if (entry is File &&
          RegExp(r'^[a-f0-9]{64}\.(jpg|bin)$').hasMatch(name)) {
        final copy = File('${target.path}/$name');
        if (!await copy.exists()) {
          final temp = File('${copy.path}.tmp');
          await entry.copy(temp.path);
          await temp.rename(copy.path);
        }
      }
    }
  }
}
