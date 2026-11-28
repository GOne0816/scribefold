/// Small, portable reference. JPEG bytes live in private files/attachment docs,
/// never in note JSON, search, undo snapshots or history payloads.
class NoteImage {
  static const maxBytes = 614400;
  final String id;
  final bool encrypted;
  final int width, height, byteLength;
  const NoteImage({
    required this.id,
    this.encrypted = false,
    required this.width,
    required this.height,
    required this.byteLength,
  });
  @override
  bool operator ==(Object other) =>
      other is NoteImage &&
      id == other.id &&
      encrypted == other.encrypted &&
      width == other.width &&
      height == other.height &&
      byteLength == other.byteLength;
  @override
  int get hashCode => Object.hash(id, width, height, byteLength, encrypted);
  double get aspectRatio => width / height;
  Map<String, dynamic> toJson() => {
    'id': id,
    if (encrypted) 'encrypted': true,
    'width': width,
    'height': height,
    'byteLength': byteLength,
  };
  factory NoteImage.fromJson(Map<String, dynamic> data) {
    final id = data['id'],
        width = data['width'],
        height = data['height'],
        length = data['byteLength'];
    if (id is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(id) ||
        width is! int ||
        height is! int ||
        length is! int ||
        width < 1 ||
        height < 1 ||
        width > 1920 ||
        height > 1920 ||
        length < 1 ||
        length > maxBytes + (data['encrypted'] == true ? 28 : 0)) {
      throw const FormatException('Invalid image reference.');
    }
    return NoteImage(
      id: id,
      width: width,
      height: height,
      byteLength: length,
      encrypted: data['encrypted'] == true,
    );
  }
}
