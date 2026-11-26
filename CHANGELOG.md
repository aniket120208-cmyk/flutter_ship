## 0.1.0

- `flutter_ship init` writes the release workflow, creates an upload keystore, sets the GitHub Actions secrets, and patches Gradle signing.
- `flutter_ship init --push` also commits and pushes the setup files.
- `flutter_ship release` tags the version from `pubspec.yaml` and pushes the tag.
- The reusable workflow builds a signed APK and AAB and attaches both to a GitHub Release.
