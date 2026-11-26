const workflowRepo = 'aniket120208-cmyk/flutter_ship';

const workflowRef = 'main';

const workflowFile = '.github/workflows/flutter-release.yml';

String get workflowUses => '$workflowRepo/$workflowFile@$workflowRef';

String releaseWorkflowYaml() => '''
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
    secrets: inherit
''';
