/// Normalize common pasted destinations without launching anything or treating
/// arbitrary URI schemes as websites. An invalid value stays in the form.
String? normalizeNoteLink(String input) {
  var value = input.trim();
  if (value.isEmpty || RegExp(r'[\s\\\x00-\x1f]').hasMatch(value)) return null;
  if (linkedNoteId(value) != null) return value;
  if (!value.contains(':') && RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(value)) {
    value = 'mailto:$value';
  }
  final explicit = RegExp(
    r'^(https?://|mailto:)',
    caseSensitive: false,
  ).hasMatch(value);
  if (!explicit) {
    if (value.contains('://') ||
        (value.contains(':') &&
            !RegExp(r'^(?:localhost|[^/:]+\.[^/:]+):\d+(?:/|$)')
                .hasMatch(value))) {
      return null;
    }
    value = 'https://$value';
  }
  final uri = Uri.tryParse(value);
  if (uri == null) return null;
  if (uri.scheme == 'mailto') {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(uri.path)
        ? uri.toString()
        : null;
  }
  if (!['http', 'https'].contains(uri.scheme) || uri.host.isEmpty) return null;
  if (!explicit && !uri.host.contains('.') && uri.host != 'localhost') {
    return null;
  }
  return uri.toString();
}

String noteDestination(String id) => 'nexa://note/$id';
String? linkedNoteId(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'nexa' ||
      uri.host != 'note' ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.pathSegments.length != 1) {
    return null;
  }
  final id = uri.pathSegments.single;
  return RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id) ? id : null;
}
