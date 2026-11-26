import 'package:flutter_ship/src/github.dart';
import 'package:flutter_ship/src/gitignore.dart';
import 'package:flutter_ship/src/gradle_patch.dart';
import 'package:flutter_ship/src/version.dart';
import 'package:flutter_ship/src/workflow.dart';
import 'package:test/test.dart';

void main() {
  test('patches the Kotlin Flutter template once', () {
    final first = patchAppBuildGradle(_kotlinTemplate, kotlinDsl: true);
    expect(first.changed, isTrue);
    expect(first.source, contains('import java.util.Properties'));
    expect(first.source, contains('keystorePropertiesFile'));
    expect(first.source, contains('create("release")'));
    expect(first.source, contains('signingConfigs.getByName("release")'));
    expect(first.source, contains('namespace = "com.example.app"'));
    expect(first.source, contains('id("dev.flutter.flutter-gradle-plugin")'));

    final second = patchAppBuildGradle(first.source, kotlinDsl: true);
    expect(second.changed, isFalse);
    expect(second.source, first.source);
  });

  test('patches the Groovy Flutter template', () {
    final patch = patchAppBuildGradle(_groovyTemplate, kotlinDsl: false);
    expect(patch.changed, isTrue);
    expect(patch.source, contains('def keystoreProperties'));
    expect(patch.source, contains("keyAlias keystoreProperties['keyAlias']"));
    expect(
      patch.source,
      contains(
        'signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug',
      ),
    );
    expect(patch.source, isNot(contains('import java.util.Properties')));
  });

  test('preserves CRLF line endings', () {
    final source = _kotlinTemplate.replaceAll('\n', '\r\n');
    final patch = patchAppBuildGradle(source, kotlinDsl: true);
    expect(patch.source, contains('\r\n'));
    expect(patch.source, isNot(contains(RegExp(r'(?<!\r)\n'))));
  });

  test('refuses a Gradle file that already defines signing', () {
    expect(
      () => patchAppBuildGradle(
        'signingConfigs {\n    release {}\n}\nandroid {\n    buildTypes {}\n}\n',
        kotlinDsl: true,
      ),
      throwsA(isA<GradlePatchException>()),
    );
  });

  test('gitignore gains keystore rules once', () {
    const existing = '.dart_tool/\nbuild/\n';
    final once = ensureGitignore(existing);
    expect(once, contains('android/key.properties'));
    expect(once, contains('*.jks'));
    expect(once, contains('upload-keystore.jks'));
    expect(ensureGitignore(once), once);
  });

  test('github slug parses https and ssh remotes', () {
    expect(
      githubSlug('https://github.com/acme/app.git'),
      'acme/app',
    );
    expect(
      githubSlug('git@github.com:acme/app.git'),
      'acme/app',
    );
    expect(githubSlug('https://gitlab.com/acme/app.git'), isNull);
  });

  test('pubspec version drops the build number', () {
    expect(pubspecVersionName('name: app\nversion: 1.2.3+45\n'), '1.2.3');
    expect(normalizeTag('1.2.3'), 'v1.2.3');
    expect(normalizeTag('v1.2.3'), 'v1.2.3');
  });

  test('release workflow calls the public reusable workflow', () {
    final yaml = releaseWorkflowYaml();
    expect(
      yaml,
      contains(
        'uses: aniket120208-cmyk/flutter_ship/.github/workflows/flutter-release.yml@main',
      ),
    );
    expect(yaml, contains('secrets: inherit'));
    expect(yaml, contains('contents: write'));
  });
}

const _kotlinTemplate = r'''
plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.app"
    compileSdk = flutter.compileSdkVersion

    defaultConfig {
        applicationId = "com.example.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
''';

const _groovyTemplate = r'''
plugins {
    id "com.android.application"
    id "kotlin-android"
    id "dev.flutter.flutter-gradle-plugin"
}

android {
    namespace "com.example.app"
    compileSdk flutter.compileSdkVersion

    defaultConfig {
        applicationId "com.example.app"
        minSdk flutter.minSdkVersion
        targetSdk flutter.targetSdkVersion
        versionCode flutter.versionCode
        versionName flutter.versionName
    }

    buildTypes {
        release {
            signingConfig signingConfigs.debug
        }
    }
}

flutter {
    source "../.."
}
''';
