import 'package:flutter_ship/src/flutter_info.dart';
import 'package:flutter_ship/src/init_command.dart';
import 'package:flutter_ship/src/workflow.dart';
import 'package:test/test.dart';

void main() {
  test('reads version and channel from flutter --version --machine', () {
    final info = parseFlutterMachineOutput(
      'Waiting for another flutter command to release the startup lock...\n'
      '{"frameworkVersion": "3.41.0", "channel": "stable", "dartSdkVersion": "3.9.0"}\n',
    );
    expect(info, isNotNull);
    expect(info!.version, '3.41.0');
    expect(info.channel, 'stable');
  });

  test('ignores output it cannot pin', () {
    expect(parseFlutterMachineOutput(''), isNull);
    expect(parseFlutterMachineOutput('not json'), isNull);
    expect(
      parseFlutterMachineOutput(
        '{"frameworkVersion": "3.41.0", "channel": "master"}',
      ),
      isNull,
    );
    expect(
      parseFlutterMachineOutput(
        '{"frameworkVersion": "3.41.0\\n evil", "channel": "stable"}',
      ),
      isNull,
    );
  });

  test('workflow pins the Flutter version when known', () {
    final yaml = releaseWorkflowYaml(
      flutterVersion: '3.41.0',
      flutterChannel: 'stable',
    );
    expect(yaml, contains('    with:\n      flutter-version: "3.41.0"\n'));
    expect(yaml, isNot(contains('flutter-channel')));
    expect(yaml, contains('    secrets: inherit\n'));
  });

  test('workflow carries a non-stable channel', () {
    final yaml = releaseWorkflowYaml(
      flutterVersion: '3.42.0-0.1.pre',
      flutterChannel: 'beta',
    );
    expect(yaml, contains('flutter-channel: beta'));
  });

  test('workflow stays unpinned without a version', () {
    final yaml = releaseWorkflowYaml();
    expect(yaml, isNot(contains('with:')));
  });

  test('init accepts --flutter-version and rejects bad values', () {
    final options = InitOptions.parse(['--flutter-version', '3.41.0']);
    expect(options.flutterVersion, '3.41.0');
    expect(
      () => InitOptions.parse(['--flutter-version', 'latest']),
      throwsFormatException,
    );
    expect(
      () => InitOptions.parse(['--flutter-version']),
      throwsFormatException,
    );
  });
}
