class GradlePatch {
  const GradlePatch({required this.source, required this.changed});

  final String source;
  final bool changed;
}

class GradlePatchException implements Exception {
  GradlePatchException(this.message);

  final String message;

  @override
  String toString() => message;
}

GradlePatch patchAppBuildGradle(String source, {required bool kotlinDsl}) {
  final crlf = source.contains('\r\n');
  var text = source.replaceAll('\r\n', '\n');
  if (text.startsWith('\uFEFF')) {
    text = text.substring(1);
  }

  if (text.contains('keystorePropertiesFile')) {
    return GradlePatch(source: source, changed: false);
  }
  if (RegExp(r'^\s*signingConfigs\s*\{', multiLine: true).hasMatch(text)) {
    throw GradlePatchException(
      'This Gradle file already has a signingConfigs block. '
      'Wire it to android/key.properties yourself, using SETUP.md as the guide.',
    );
  }
  if (!RegExp(r'^android\s*\{', multiLine: true).hasMatch(text)) {
    throw GradlePatchException(
        'No android { } block found in the app Gradle file.');
  }

  final buildTypes = RegExp(
    r'^([ \t]*)buildTypes\s*\{',
    multiLine: true,
  ).firstMatch(text);
  if (buildTypes == null) {
    throw GradlePatchException(
        'No buildTypes { } block found in the app Gradle file.');
  }

  text = _replaceDebugSigning(text, kotlinDsl: kotlinDsl);
  text = _insertSigningConfigs(text, kotlinDsl: kotlinDsl);
  text = _insertKeystoreLoader(text, kotlinDsl: kotlinDsl);
  if (kotlinDsl) {
    text = _insertKotlinImports(text);
  }

  if (crlf) {
    text = text.replaceAll('\n', '\r\n');
  }
  return GradlePatch(source: text, changed: true);
}

String _replaceDebugSigning(String text, {required bool kotlinDsl}) {
  if (kotlinDsl) {
    final line = RegExp(
      r'^([ \t]*)signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)[ \t]*$',
      multiLine: true,
    ).firstMatch(text);
    if (line == null) {
      throw GradlePatchException(
        'Could not find signingConfig = signingConfigs.getByName("debug") '
        'in android/app/build.gradle.kts. The Flutter template uses that line '
        'for the release build. Update the release signingConfig by hand.',
      );
    }
    final pad = line.group(1)!;
    final replacement = '''
${pad}signingConfig = if (keystorePropertiesFile.exists())
$pad    signingConfigs.getByName("release")
$pad else
$pad    signingConfigs.getByName("debug")''';
    return text.replaceRange(line.start, line.end, replacement);
  }

  final line = RegExp(
    r'^([ \t]*)signingConfig\s+signingConfigs\.debug[ \t]*$',
    multiLine: true,
  ).firstMatch(text);
  if (line == null) {
    throw GradlePatchException(
      'Could not find `signingConfig signingConfigs.debug` '
      'in android/app/build.gradle. Update the release signingConfig by hand.',
    );
  }
  final pad = line.group(1)!;
  return text.replaceRange(
    line.start,
    line.end,
    '${pad}signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug',
  );
}

String _insertSigningConfigs(String text, {required bool kotlinDsl}) {
  final buildTypes = RegExp(
    r'^([ \t]*)buildTypes\s*\{',
    multiLine: true,
  ).firstMatch(text)!;
  final indent = buildTypes.group(1)!;
  final unit = indent.contains('\t') ? '\t' : '    ';
  String at(int level) => '$indent${unit * level}';

  final block = kotlinDsl
      ? '''
${at(0)}signingConfigs {
${at(1)}create("release") {
${at(2)}if (keystorePropertiesFile.exists()) {
${at(3)}keyAlias = keystoreProperties["keyAlias"] as String
${at(3)}keyPassword = keystoreProperties["keyPassword"] as String
${at(3)}storeFile = file(keystoreProperties["storeFile"] as String)
${at(3)}storePassword = keystoreProperties["storePassword"] as String
${at(2)}}
${at(1)}}
${at(0)}}

'''
      : '''
${at(0)}signingConfigs {
${at(1)}release {
${at(2)}if (keystorePropertiesFile.exists()) {
${at(3)}keyAlias keystoreProperties['keyAlias']
${at(3)}keyPassword keystoreProperties['keyPassword']
${at(3)}storeFile file(keystoreProperties['storeFile'])
${at(3)}storePassword keystoreProperties['storePassword']
${at(2)}}
${at(1)}}
${at(0)}}

''';
  return text.replaceRange(buildTypes.start, buildTypes.start, block);
}

String _insertKeystoreLoader(String text, {required bool kotlinDsl}) {
  final android = RegExp(r'^android\s*\{', multiLine: true).firstMatch(text)!;
  final block = kotlinDsl
      ? '''
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

'''
      : '''
def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

''';
  return text.replaceRange(android.start, android.start, block);
}

String _insertKotlinImports(String text) {
  const imports = '''
import java.io.FileInputStream
import java.util.Properties

''';
  if (text.contains('import java.util.Properties') &&
      text.contains('import java.io.FileInputStream')) {
    return text;
  }
  return '$imports$text';
}
