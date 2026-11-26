#!/usr/bin/env dart

import 'dart:io';

import 'package:flutter_ship/src/init_command.dart';
import 'package:flutter_ship/src/version.dart';

const usage = '''
flutter_ship $packageVersion

One command to publish signed Flutter Android builds on GitHub Releases.

  flutter pub global activate --source git https://github.com/aniket120208-cmyk/flutter_ship.git
  flutter_ship init
  flutter_ship release

Commands:
  init       Add the release workflow, keystore, and GitHub Actions secrets
  release    Tag the current version and push it

Run flutter_ship <command> --help for options.
''';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    stdout.writeln(usage);
    exit(0);
  }
  if (args.first == '--version' || args.first == '-v') {
    stdout.writeln(packageVersion);
    exit(0);
  }

  try {
    switch (args.first) {
      case 'init':
        final rest = args.sublist(1);
        if (rest.contains('--help') || rest.contains('-h')) {
          stdout.writeln(initUsage);
          return;
        }
        final options = InitOptions.parse(rest);
        await InitCommand(options).run();
      case 'release':
        await runRelease(args.sublist(1));
      default:
        stderr.writeln('Unknown command: ${args.first}\n');
        stderr.writeln(usage);
        exit(64);
    }
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exit(64);
  } on ShipException catch (error) {
    stderr.writeln(error.message);
    exit(1);
  }
}
