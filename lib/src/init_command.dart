import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_ship/src/flutter_info.dart';
import 'package:flutter_ship/src/github.dart';
import 'package:flutter_ship/src/gitignore.dart';
import 'package:flutter_ship/src/gradle_patch.dart';
import 'package:flutter_ship/src/version.dart';
import 'package:flutter_ship/src/workflow.dart';

const initUsage = '''
Set up GitHub Releases for this Flutter app.

Usage:
  flutter_ship init [--password <secret>] [--alias upload] [--force]
                    [--skip-secrets] [--skip-gradle] [--push]
                    [--flutter-version <x.y.z>] [--auto] [--branch <name>]

Writes .github/workflows/release.yml, creates an upload keystore if you
do not have one, stores the signing secrets on the GitHub repo, and
points the Android release build at android/key.properties.

The release build is pinned to the Flutter version installed on this
machine so GitHub builds with the same toolchain you build with. Pass
--flutter-version to pin a different one.

With --auto, every push to the release branch builds and publishes a new
release with the next patch version, so no pubspec edit and no
flutter_ship release are needed. The branch defaults to the current one.

With --push, the changed setup files are also committed and pushed.
''';

const releaseUsage = '''
Tag the current commit and push it so GitHub Actions publishes a release.

Usage:
  flutter_ship release [version]

With no version, the version name from pubspec.yaml is used.
`1.2.3+45` becomes tag v1.2.3.
''';

class ShipException implements Exception {
  ShipException(this.message);

  final String message;

  @override
  String toString() => message;
}

class InitOptions {
  InitOptions({
    this.password,
    this.alias = 'upload',
    this.force = false,
    this.skipSecrets = false,
    this.skipGradle = false,
    this.push = false,
    this.flutterVersion,
    this.auto = false,
    this.branch,
  });

  final String? password;
  final String alias;
  final bool force;
  final bool skipSecrets;
  final bool skipGradle;
  final bool push;
  final String? flutterVersion;
  final bool auto;
  final String? branch;

  static InitOptions parse(List<String> args) {
    String? password;
    var alias = 'upload';
    var force = false;
    var skipSecrets = false;
    var skipGradle = false;
    var push = false;
    String? flutterVersion;
    var auto = false;
    String? branch;

    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      switch (arg) {
        case '--password':
          password = _takeValue(args, ++i, arg);
        case '--alias':
          alias = _takeValue(args, ++i, arg);
        case '--force':
          force = true;
        case '--skip-secrets':
          skipSecrets = true;
        case '--skip-gradle':
          skipGradle = true;
        case '--push':
          push = true;
        case '--auto':
          auto = true;
        case '--branch':
          branch = _takeValue(args, ++i, arg);
          if (!isValidBranch(branch)) {
            throw FormatException('Not a branch name: $branch');
          }
        case '--flutter-version':
          flutterVersion = _takeValue(args, ++i, arg);
          if (!isValidFlutterVersion(flutterVersion)) {
            throw FormatException(
              'Not a Flutter version: $flutterVersion (expected 3.41.0)',
            );
          }
        default:
          throw FormatException('Unknown option: $arg\n\n$initUsage');
      }
    }
    return InitOptions(
      password: password,
      alias: alias,
      force: force,
      skipSecrets: skipSecrets,
      skipGradle: skipGradle,
      push: push,
      flutterVersion: flutterVersion,
      auto: auto,
      branch: branch,
    );
  }

  static String _takeValue(List<String> args, int index, String flag) {
    if (index >= args.length || args[index].startsWith('--')) {
      throw FormatException('Missing value for $flag');
    }
    return args[index];
  }
}

class InitCommand {
  InitCommand(this.options, {Directory? project})
      : project = project ?? Directory.current;

  final InitOptions options;
  final Directory project;

  Future<void> run() async {
    final root = project.absolute;
    _requireFlutterApp(root);
    final slug = await _githubSlug(root);

    stdout.writeln('Setting up GitHub releases for $slug');
    stdout.writeln('Workflow: $workflowUses');

    if (!options.skipSecrets) {
      await _requireGhAuth();
    }

    final flutter = await _resolveFlutter();
    final branch = options.auto ? await _releaseBranch(root) : 'main';

    _writeGitignore(root);
    _writeWorkflow(root, flutter, branch);
    if (!options.skipGradle) {
      _patchGradle(root);
    }

    final keystore =
        File('${root.path}${Platform.pathSeparator}upload-keystore.jks');
    String? createdPassword;
    var createdKeystore = false;
    if (!keystore.existsSync()) {
      if (options.skipSecrets) {
        throw ShipException(
          'No upload-keystore.jks in this project. Re-run without --skip-secrets '
          'so a keystore can be created and uploaded.',
        );
      }
      final password = options.password ?? _generatePassword();
      createdPassword = options.password == null ? password : null;
      createdKeystore = true;
      await _createKeystore(keystore, password);
      if (createdPassword != null) {
        stdout.writeln('');
        stdout.writeln(
            'Keystore password (save it now, in case a later step fails):');
        stdout.writeln('  $createdPassword');
      }
    }

    if (!options.skipSecrets) {
      final password = options.password ?? createdPassword;
      if (password == null) {
        throw ShipException(
          'upload-keystore.jks already exists. Pass --password <keystore-password> '
          'so the GitHub Actions secrets can be set, or pass --skip-secrets.',
        );
      }
      await _setSecrets(
        slug: slug,
        keystore: keystore,
        password: password,
      );
    }

    final setupPaths = <String>[
      '.github/workflows/release.yml',
      '.gitignore',
      if (!options.skipGradle) _gradleRelativePath(root),
    ];
    if (options.push) {
      await _commitAndPush(root, setupPaths);
    }

    stdout.writeln('');
    stdout.writeln('Setup is in place for $slug.');
    if (createdPassword != null) {
      stdout.writeln('');
      stdout.writeln(
          'Save this keystore password. It is not stored in the project.');
      stdout.writeln('  $createdPassword');
    }
    if (createdKeystore) {
      stdout.writeln('');
      stdout.writeln(
        'Copy ${keystore.path} to a backup disk or password manager. '
        'Losing that file means you cannot ship updates for this Android app.',
      );
    }
    stdout.writeln('');
    if (options.push && options.auto) {
      stdout.writeln('Every push to $branch now publishes a release.');
    } else if (options.push) {
      stdout.writeln('Publish a release with:');
      stdout.writeln('  flutter_ship release');
    } else {
      stdout.writeln(
        options.auto
            ? 'Commit the setup files and push. Every push to $branch '
                'publishes a release:'
            : 'Commit the setup files, push, then release:',
      );
      stdout.writeln('  git add ${setupPaths.join(' ')}');
      stdout.writeln('  git commit -m "Add GitHub release workflow"');
      stdout.writeln('  git push');
      if (!options.auto) stdout.writeln('  flutter_ship release');
    }
  }

  String _gradleRelativePath(Directory root) {
    final kts = File(
      '${root.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle.kts',
    );
    return kts.existsSync()
        ? 'android/app/build.gradle.kts'
        : 'android/app/build.gradle';
  }

  Future<void> _commitAndPush(Directory root, List<String> paths) async {
    final status = await _run(
      'git',
      ['-C', root.path, 'status', '--porcelain', '--', ...paths],
    );
    if (status.exitCode != 0) {
      throw ShipException('git status failed.\n${status.stderr}');
    }
    if (status.stdout.toString().trim().isEmpty) {
      stdout.writeln('Setup files are already committed');
    } else {
      final add = await _run('git', ['-C', root.path, 'add', '--', ...paths]);
      if (add.exitCode != 0) {
        throw ShipException('git add failed.\n${add.stderr}${add.stdout}');
      }
      final commit = await _run('git', [
        '-C',
        root.path,
        'commit',
        '-m',
        'Add GitHub release workflow',
        '--',
        ...paths,
      ]);
      if (commit.exitCode != 0) {
        throw ShipException(
          'git commit failed.\n${commit.stderr}${commit.stdout}',
        );
      }
      stdout.writeln('Committed ${paths.join(', ')}');
    }
    final push = await _run(
      'git',
      ['-C', root.path, 'push', '-u', 'origin', 'HEAD'],
    );
    if (push.exitCode != 0) {
      throw ShipException(
        'The setup was committed locally but the push failed.\n'
        '${push.stderr}${push.stdout}',
      );
    }
    stdout.writeln('Pushed to origin');
  }

  void _requireFlutterApp(Directory root) {
    final pubspec = File('${root.path}${Platform.pathSeparator}pubspec.yaml');
    if (!pubspec.existsSync()) {
      throw ShipException(
        'No pubspec.yaml here. Run flutter_ship init from the root of a Flutter app.',
      );
    }
    final gradleKts = File(
      '${root.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle.kts',
    );
    final gradle = File(
      '${root.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle',
    );
    if (!gradleKts.existsSync() && !gradle.existsSync()) {
      throw ShipException(
        'No android/app/build.gradle(.kts). This command sets up an Android release.',
      );
    }
  }

  Future<String> _githubSlug(Directory root) async {
    final result = await _run('git', [
      '-C',
      root.path,
      'remote',
      'get-url',
      'origin',
    ]);
    if (result.exitCode != 0) {
      throw ShipException(
        'This folder has no git remote named origin. Create a GitHub repo, then:\n'
        '  git remote add origin https://github.com/OWNER/REPO.git',
      );
    }
    final slug = githubSlug(result.stdout.toString());
    if (slug == null) {
      throw ShipException(
        'origin is not a GitHub remote (${result.stdout.toString().trim()}). '
        'flutter_ship publishes GitHub Releases.',
      );
    }
    return slug;
  }

  Future<String> _releaseBranch(Directory root) async {
    final requested = options.branch;
    if (requested != null) return requested;
    final result = await _run(
      'git',
      ['-C', root.path, 'rev-parse', '--abbrev-ref', 'HEAD'],
    );
    final name = '${result.stdout}'.trim();
    if (result.exitCode != 0 || name == 'HEAD' || !isValidBranch(name)) {
      return 'main';
    }
    return name;
  }

  Future<FlutterInfo?> _resolveFlutter() async {
    final requested = options.flutterVersion;
    if (requested != null) {
      stdout.writeln('Pinning Flutter $requested');
      return FlutterInfo(version: requested, channel: 'stable');
    }
    if (await _resolveExecutable('flutter') == null) {
      stdout.writeln(
        'flutter was not found on PATH. The release build will use the '
        'latest stable Flutter. Re-run with --flutter-version to pin one.',
      );
      return null;
    }
    final ProcessResult result;
    try {
      result = await _run('flutter', ['--version', '--machine']);
    } on ProcessException {
      return null;
    }
    final info = result.exitCode == 0
        ? parseFlutterMachineOutput('${result.stdout}')
        : null;
    if (info == null) {
      stdout.writeln(
        'Could not read the local Flutter version. The release build will use '
        'the latest stable Flutter. Re-run with --flutter-version to pin one.',
      );
      return null;
    }
    stdout.writeln('Pinning Flutter ${info.version} (${info.channel})');
    return info;
  }

  void _writeWorkflow(Directory root, FlutterInfo? flutter, String branch) {
    final file = File(
      '${root.path}${Platform.pathSeparator}.github${Platform.pathSeparator}workflows${Platform.pathSeparator}release.yml',
    );
    final next = releaseWorkflowYaml(
      flutterVersion: flutter?.version,
      flutterChannel: flutter?.channel,
      auto: options.auto,
      branch: branch,
    );
    if (file.existsSync()) {
      final current = file.readAsStringSync().replaceAll('\r\n', '\n');
      if (current == next) {
        stdout.writeln('Workflow already present: ${file.path}');
        return;
      }
      if (!options.force) {
        throw ShipException(
          '${file.path} already exists and differs. Re-run with --force to replace it.',
        );
      }
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(next);
    stdout.writeln('Wrote ${file.path}');
  }

  void _writeGitignore(Directory root) {
    final file = File('${root.path}${Platform.pathSeparator}.gitignore');
    final current = file.existsSync() ? file.readAsStringSync() : null;
    final next = ensureGitignore(current);
    if (next == current) {
      stdout.writeln('.gitignore already ignores the keystore');
      return;
    }
    file.writeAsStringSync(next);
    stdout.writeln('Updated ${file.path}');
  }

  void _patchGradle(Directory root) {
    final sep = Platform.pathSeparator;
    final kts =
        File('${root.path}${sep}android${sep}app${sep}build.gradle.kts');
    final groovy = File('${root.path}${sep}android${sep}app${sep}build.gradle');
    final file = kts.existsSync() ? kts : groovy;
    final GradlePatch patch;
    try {
      patch = patchAppBuildGradle(
        file.readAsStringSync(),
        kotlinDsl: file.path.endsWith('.kts'),
      );
    } on GradlePatchException catch (error) {
      throw ShipException(error.message);
    }
    if (!patch.changed) {
      stdout.writeln('Gradle already reads key.properties');
      return;
    }
    file.writeAsStringSync(patch.source);
    stdout.writeln('Updated ${file.path}');
  }

  Future<void> _createKeystore(File keystore, String password) async {
    final keytool = await _findKeytool();
    stdout.writeln('Creating ${keystore.path}');
    final result = await Process.run(keytool, [
      '-genkeypair',
      '-v',
      '-keystore',
      keystore.path,
      '-storetype',
      'JKS',
      '-keyalg',
      'RSA',
      '-keysize',
      '2048',
      '-validity',
      '10000',
      '-alias',
      options.alias,
      '-storepass',
      password,
      '-keypass',
      password,
      '-dname',
      'CN=Android Upload, OU=Mobile, O=Flutter Ship, L=NA, ST=NA, C=US',
    ]);
    if (result.exitCode != 0) {
      throw ShipException(
        'keytool failed:\n${result.stderr}\n${result.stdout}',
      );
    }
    stdout.writeln('Created upload keystore');
  }

  Future<void> _setSecrets({
    required String slug,
    required File keystore,
    required String password,
  }) async {
    final bytes = await keystore.readAsBytes();
    final encoded = base64Encode(bytes);
    final values = {
      'ANDROID_KEYSTORE_BASE64': encoded,
      'ANDROID_KEYSTORE_PASSWORD': password,
      'ANDROID_KEY_ALIAS': options.alias,
      'ANDROID_KEY_PASSWORD': password,
    };
    for (final entry in values.entries) {
      await _ghSecretSet(slug, entry.key, entry.value);
      stdout.writeln('Set secret ${entry.key} on $slug');
    }
  }

  Future<void> _ghSecretSet(String slug, String name, String value) async {
    if (await _resolveExecutable('gh') == null) {
      throw ShipException(
        'GitHub CLI (gh) is not installed. Install it from https://cli.github.com/ '
        'and run: gh auth login',
      );
    }
    final process = await Process.start(
      'gh',
      ['secret', 'set', name, '--repo', slug],
      runInShell: Platform.isWindows,
      environment: const {'GH_PROMPT_DISABLED': '1'},
    );
    final stderrFuture = process.stderr.transform(utf8.decoder).join();
    final stdoutFuture = process.stdout.transform(utf8.decoder).join();
    process.stdin.add(utf8.encode(value));
    await process.stdin.close();
    final code = await process.exitCode;
    final stderrText = await stderrFuture;
    final stdoutText = await stdoutFuture;
    if (code != 0) {
      throw ShipException(
        'Could not set secret $name on $slug.\n$stderrText$stdoutText',
      );
    }
  }

  Future<void> _requireGhAuth() async {
    final gh = await _resolveExecutable('gh');
    if (gh == null) {
      throw ShipException(
        'GitHub CLI (gh) is not installed. Install it from https://cli.github.com/ '
        'and run: gh auth login',
      );
    }
    final result = await _run(gh, ['auth', 'status']);
    if (result.exitCode != 0) {
      throw ShipException(
        'GitHub CLI is not logged in. Run: gh auth login\n${result.stderr}',
      );
    }
  }

  Future<String> _findKeytool() async {
    final direct = await _resolveExecutable('keytool');
    if (direct != null && !direct.toLowerCase().endsWith('.cmd')) {
      return direct;
    }
    final javaHome = Platform.environment['JAVA_HOME'];
    if (javaHome != null && javaHome.isNotEmpty) {
      final candidate = File(
        '$javaHome${Platform.pathSeparator}bin${Platform.pathSeparator}keytool${Platform.isWindows ? '.exe' : ''}',
      );
      if (candidate.existsSync()) return candidate.path;
    }
    final fromFlutter = await _keytoolFromFlutterDoctor();
    if (fromFlutter != null) return fromFlutter;
    throw ShipException(
      'keytool was not found. Install a JDK (Android Studio includes one) '
      'and put its bin directory on PATH, or set JAVA_HOME.',
    );
  }

  Future<String?> _keytoolFromFlutterDoctor() async {
    final flutter = await _resolveExecutable('flutter');
    if (flutter == null) return null;
    stdout.writeln('keytool is not on PATH. Checking Flutter for a JDK...');
    final result = await _run(flutter, ['doctor', '-v']);
    final output = '${result.stdout}\n${result.stderr}';
    final match = RegExp(r'Java binary at:\s*(.+)').firstMatch(output);
    if (match == null) return null;
    final javaPath = match.group(1)!.trim();
    final keytoolName = Platform.isWindows ? 'keytool.exe' : 'keytool';
    final candidate = File(
      '${File(javaPath).parent.path}${Platform.pathSeparator}$keytoolName',
    );
    if (candidate.existsSync()) return candidate.path;
    return null;
  }
}

String _generatePassword() {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  final random = Random.secure();
  return List.generate(
    24,
    (_) => alphabet[random.nextInt(alphabet.length)],
  ).join();
}

Future<void> runRelease(List<String> args, {Directory? project}) async {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln(releaseUsage);
    return;
  }
  if (args.length > 1) {
    throw ShipException('Too many arguments.\n\n$releaseUsage');
  }
  final root = (project ?? Directory.current).absolute;
  final pubspecFile = File('${root.path}${Platform.pathSeparator}pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    throw ShipException('No pubspec.yaml here. Run this from a Flutter app.');
  }
  final workflow = File(
    '${root.path}${Platform.pathSeparator}.github${Platform.pathSeparator}workflows${Platform.pathSeparator}release.yml',
  );
  if (!workflow.existsSync()) {
    throw ShipException(
        'No release workflow yet. Run flutter_ship init first.');
  }

  final tag = args.isEmpty
      ? _tagFromPubspec(pubspecFile.readAsStringSync())
      : normalizeTag(args.single);

  final status = await _run('git', ['-C', root.path, 'status', '--porcelain']);
  if (status.exitCode != 0) {
    throw ShipException('git status failed.\n${status.stderr}');
  }
  if (status.stdout.toString().trim().isNotEmpty) {
    throw ShipException(
      'Commit or stash your changes before releasing. The tag is cut from HEAD.\n'
      '${status.stdout}',
    );
  }

  final existing = await _run(
    'git',
    ['-C', root.path, 'rev-parse', '-q', '--verify', 'refs/tags/$tag'],
  );
  if (existing.exitCode == 0) {
    throw ShipException('Tag $tag already exists.');
  }

  stdout.writeln('Tagging $tag');
  final tagged = await _run('git', ['-C', root.path, 'tag', tag]);
  if (tagged.exitCode != 0) {
    throw ShipException('git tag failed.\n${tagged.stderr}');
  }
  final pushed = await _run('git', ['-C', root.path, 'push', 'origin', tag]);
  if (pushed.exitCode != 0) {
    throw ShipException(
      'The tag was created locally but the push failed.\n${pushed.stderr}${pushed.stdout}',
    );
  }
  stdout.writeln('Pushed $tag. GitHub Actions is building the release.');
}

String _tagFromPubspec(String pubspec) {
  final name = pubspecVersionName(pubspec);
  if (name == null) {
    throw ShipException(
      'No version: line in pubspec.yaml. Pass one: flutter_ship release 1.2.3',
    );
  }
  return normalizeTag(name);
}

Future<ProcessResult> _run(String executable, List<String> args) {
  final shell = Platform.isWindows &&
      (executable.toLowerCase().endsWith('.cmd') ||
          executable.toLowerCase().endsWith('.bat') ||
          executable == 'git' ||
          executable == 'flutter' ||
          executable == 'gh');
  return Process.run(
    executable,
    args,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
    runInShell: shell,
  );
}

Future<String?> _resolveExecutable(String name) async {
  if (Platform.isWindows) {
    final result = await Process.run(
      'where.exe',
      [name],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (result.exitCode != 0) return null;
    final line = (result.stdout as String)
        .split(RegExp(r'\r?\n'))
        .map((item) => item.trim())
        .firstWhere((item) => item.isNotEmpty, orElse: () => '');
    return line.isEmpty ? null : line;
  }
  final result = await Process.run('which', [name]);
  if (result.exitCode != 0) return null;
  final line = (result.stdout as String).trim();
  return line.isEmpty ? null : line.split('\n').first.trim();
}
