# flutter_ship

One command sets up signed Flutter Android releases on GitHub. Push a version tag and the APK and AAB show up on the repo’s Releases page.

Anyone with Flutter, the GitHub CLI, and a JDK can use it. The build itself stays in this public repo, so app projects only get a short workflow file.

## Install

```bash
dart pub global activate flutter_ship
```

If the command says the Pub cache `bin` folder is not on `PATH`, add the folder it prints, then open a new terminal.

- Windows: add `%LOCALAPPDATA%\Pub\Cache\bin` (or the folder it printed) to your user `Path` in Environment Variables.
- macOS and Linux: add `export PATH="$PATH:$HOME/.pub-cache/bin"` to your shell profile.

Check it with `flutter_ship --version`. To update later, run the same install command again.

## Set up an app

Log in to the GitHub CLI once per machine with `gh auth login`. Then, from the Flutter app (the folder that contains `pubspec.yaml`):

```bash
flutter_ship init --push
flutter_ship release
```

That is the whole setup. `--push` commits the files `init` changed and pushes them. Leave it off if you would rather review and commit them yourself.

`init` does five things:

- writes `.github/workflows/release.yml`, pinned to your local Flutter version so the GitHub build matches your machine
- creates `upload-keystore.jks` when you do not already have one
- stores the keystore and passwords as Actions secrets on that GitHub repo
- points `android/app/build.gradle` or `build.gradle.kts` at `key.properties`

It prints a keystore password once. Save that password and keep a copy of `upload-keystore.jks`. Both are required to ship later updates. The keystore file is added to `.gitignore`.

Without `--push`, commit the files it changed and push before releasing:

```bash
git add .github/workflows/release.yml .gitignore android/app
git commit -m "Add GitHub release workflow"
git push
flutter_ship release
```

`release` tags the version in `pubspec.yaml` (`1.2.3+45` becomes `v1.2.3`) and pushes the tag. To pick the tag yourself:

```bash
flutter_ship release 1.2.3
```

After you upgrade Flutter on your machine, refresh the pin and push:

```bash
flutter_ship init --force --skip-secrets --push
```

Open the app repo’s **Actions** tab while the build runs, then **Releases** when it finishes.

## What you need

- A Flutter app with an `android/` folder
- The app pushed to GitHub, with `origin` pointing at that repo
- [GitHub CLI](https://cli.github.com/), logged in (`gh auth login`)
- `keytool` from a JDK (Android Studio’s JDK is enough)

This repository has to stay **public**. Other projects call its reusable workflow at:

`aniket120208-cmyk/flutter_ship/.github/workflows/flutter-release.yml@main`

## Release on every push

```bash
flutter_ship init --auto --push
```

After that, each push to the branch you ran it on builds and publishes a release. The version is the next patch after your latest `v*` tag, for example `v1.0.0` becomes `v1.0.1`. To jump to a new minor or major version, set a higher `version:` in `pubspec.yaml`. The run number is used as the Android build number, so every build is installable over the previous one. Changes to `*.md` files do not trigger a release.

Run `flutter_ship init --auto --force --skip-secrets --push` in an app that is already set up to switch it to this mode.

## Useful flags

- `--auto` publishes a release on every push to the release branch
- `--branch <name>` sets that branch (default: the current branch)

- `--push` commits the setup files and pushes them to `origin`
- `--password <existing-keystore-password>` reuses a keystore that is already in the project
- `--alias <name>` sets the key alias (default `upload`)
- `--flutter-version <x.y.z>` pins the Flutter version used on GitHub (default: the version installed on this machine)
- `--force` replaces an existing `release.yml`
- `--skip-secrets` writes files only and leaves GitHub secrets alone
- `--skip-gradle` leaves the Gradle file untouched

Pass `--password` when `upload-keystore.jks` is already in the project and the GitHub secrets still need to be set. The alias must match the alias inside that keystore (`upload` is the one `init` creates).

## Manual setup

The same steps by hand (keystore, secrets, Gradle) are in [SETUP.md](SETUP.md). A copy-paste workflow is in [example/release.yml](example/release.yml).
