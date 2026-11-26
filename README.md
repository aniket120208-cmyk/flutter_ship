# flutter_ship

Release your Flutter Android app to GitHub Releases (signed APK + AAB) by pushing a tag.

- `.github/workflows/flutter-release.yml` : the reusable workflow
- `examples/release.yml` : copy this into your Flutter project at `.github/workflows/release.yml`
- `SETUP.md` : keystore, secrets and Gradle setup

Quick start: follow SETUP.md, add the example workflow to your project, then run
`git tag v1.0.0 && git push origin v1.0.0`.
