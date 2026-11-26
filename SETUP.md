# Setup (manual, until the `init` CLI exists)

## 1. Create an upload keystore

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias upload
```

Keep this file safe and never commit it. Add to `.gitignore`:

```
android/key.properties
*.jks
```

## 2. Add GitHub secrets (repo → Settings → Secrets and variables → Actions)

With the GitHub CLI:

```bash
base64 -w0 upload-keystore.jks | gh secret set ANDROID_KEYSTORE_BASE64   # macOS: base64 -i upload-keystore.jks
gh secret set ANDROID_KEYSTORE_PASSWORD
gh secret set ANDROID_KEY_ALIAS
gh secret set ANDROID_KEY_PASSWORD
```

## 3. Make Gradle read `key.properties`

**android/app/build.gradle.kts**

```kotlin
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    // ...
    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }
    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug") // local builds without a keystore
        }
    }
}
```

(Groovy `build.gradle` users: same idea with `def keystoreProperties = new Properties()` and `keystoreProperties.load(new FileInputStream(...))`.)

## 4. Release

Bump `version:` in `pubspec.yaml`, commit, then:

```bash
git tag v1.0.0 && git push origin v1.0.0
```

The APK and AAB appear on the GitHub Releases page.
