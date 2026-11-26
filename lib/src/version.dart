const packageVersion = '0.1.3';

String? pubspecVersionName(String pubspec) {
  final match = RegExp(
    '^version:\\s*[\'"]?([0-9][0-9A-Za-z.\\-]*)',
    multiLine: true,
  ).firstMatch(pubspec);
  return match?.group(1);
}

String normalizeTag(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('Version is empty.');
  }
  final version = trimmed.startsWith('v') ? trimmed.substring(1) : trimmed;
  if (!RegExp(r'^[0-9A-Za-z.\-]+$').hasMatch(version)) {
    throw FormatException('Not a version tag: $raw');
  }
  return 'v$version';
}
