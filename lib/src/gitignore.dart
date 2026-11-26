const gitignoreEntries = <String>[
  'android/key.properties',
  '*.jks',
  'upload-keystore.jks',
];

String ensureGitignore(String? existing) {
  final current = existing ?? '';
  final crlf = current.contains('\r\n');
  final normalized = current.replaceAll('\r\n', '\n');
  final present = normalized
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toSet();

  final missing = [
    for (final entry in gitignoreEntries)
      if (!present.contains(entry)) entry,
  ];
  if (missing.isEmpty) {
    return current;
  }

  final buffer = StringBuffer(normalized);
  if (normalized.isNotEmpty && !normalized.endsWith('\n')) {
    buffer.writeln();
  }
  for (final entry in missing) {
    buffer.writeln(entry);
  }
  final text = buffer.toString();
  return crlf ? text.replaceAll('\n', '\r\n') : text;
}
