## 0.1.1

- `flutter_ship init` pins the release build to the Flutter version installed on your machine, so GitHub builds with the same Flutter and Gradle setup you build with.
- `flutter_ship init --flutter-version <x.y.z>` pins a specific version.
- The reusable workflow accepts a `flutter-channel` input (`stable` or `beta`) for use with `flutter-version`.

## 0.1.0

- `flutter_ship init` writes the release workflow, creates an upload keystore, sets the GitHub Actions secrets, and patches Gradle signing.
- `flutter_ship init --push` also commits and pushes the setup files.
- `flutter_ship release` tags the version from `pubspec.yaml` and pushes the tag.
- The reusable workflow builds a signed APK and AAB and attaches both to a GitHub Release.
