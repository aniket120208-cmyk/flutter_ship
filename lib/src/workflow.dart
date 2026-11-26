const workflowRepo = 'aniket120208-cmyk/flutter_ship';

const workflowRef = 'main';

const workflowFile = '.github/workflows/flutter-release.yml';

String get workflowUses => '$workflowRepo/$workflowFile@$workflowRef';

final _branchPattern = RegExp(r'^[A-Za-z0-9._/-]+$');

bool isValidBranch(String value) => _branchPattern.hasMatch(value);

String releaseWorkflowYaml({
  String? flutterVersion,
  String? flutterChannel,
  bool auto = false,
  String branch = 'main',
}) {
  final inputs = <String>[
    if (auto) '      auto-version: \${{ github.ref_type == \'branch\' }}',
    if (flutterVersion != null) '      flutter-version: "$flutterVersion"',
    if (flutterVersion != null &&
        flutterChannel != null &&
        flutterChannel != 'stable')
      '      flutter-channel: $flutterChannel',
  ];
  final withBlock =
      inputs.isEmpty ? '' : '    with:\n${inputs.join('\n')}\n';
  final triggers = auto
      ? '''
on:
  push:
    branches:
      - $branch
    tags:
      - "v*"
    paths-ignore:
      - "**.md"
  workflow_dispatch:

concurrency:
  group: release
  cancel-in-progress: false
'''
      : '''
on:
  push:
    tags:
      - "v*"
''';
  return '''
name: Release

$triggers
jobs:
  release:
    permissions:
      contents: write
    uses: $workflowUses
$withBlock    secrets: inherit
''';
}
