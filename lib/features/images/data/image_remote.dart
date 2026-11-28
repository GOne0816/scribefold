import 'dart:typed_data';

import '../domain/note_image.dart';

class ImageSyncException extends FormatException {
  const ImageSyncException(super.message);
}

abstract class ImageRemote {
  Future<Uint8List?> downloadImage(String noteId, NoteImage image);
}
