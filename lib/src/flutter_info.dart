import 'dart:convert';

final _versionPattern = RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.]+)?$');

class FlutterInfo {
  const FlutterInfo({required this.version, required this.channel});

  final String version;
  final String channel;
}

bool isValidFlutterVersion(String value) => _versionPattern.hasMatch(value);

FlutterInfo? parseFlutterMachineOutput(String output) {
  final start = output.indexOf('{');
  final end = output.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(output.substring(start, end + 1));
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, Object?>) return null;
  final version = decoded['frameworkVersion'];
  final channel = decoded['channel'];
  if (version is! String || channel is! String) return null;
  if (!isValidFlutterVersion(version)) return null;
  if (channel != 'stable' && channel != 'beta') return null;
  return FlutterInfo(version: version, channel: channel);
}
