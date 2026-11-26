const workflowRepo = 'aniket120208-cmyk/flutter_ship';

const workflowRef = 'main';

const workflowFile = '.github/workflows/flutter-release.yml';

String get workflowUses => '$workflowRepo/$workflowFile@$workflowRef';

String releaseWorkflowYaml({String? flutterVersion, String? flutterChannel}) {
  final inputs = <String>[
    if (flutterVersion != null) '      flutter-version: "$flutterVersion"',
    if (flutterVersion != null &&
        flutterChannel != null &&
        flutterChannel != 'stable')
      '      flutter-channel: $flutterChannel',
  ];
  final withBlock =
      inputs.isEmpty ? '' : '    with:\n${inputs.join('\n')}\n';
  return '''
name: Release

on:
  push:
    tags:
      - "v*"

jobs:
  release:
    permissions:
      contents: write
    uses: $workflowUses
$withBlock    secrets: inherit
''';
}
