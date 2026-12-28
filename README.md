# DocScanner

Offline document scanner built with Flutter.

## Android development

Use Flutter 3.50.2 and JDK 25. The Android build uses Gradle 9.5.0, the Android Gradle Plugin 9.3.1, and NDK 28.2.13676358. Install the matching SDK platform and NDK through Android Studio. Run `flutter doctor -v` to confirm Flutter is using the intended JDK.

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter run -d <android-device>
```

## Android release notes

The Android application ID is `com.devhoppers.docscanner`.

Release signing is loaded from `android/key.properties` when present. If that
file is missing, local release builds fall back to the debug signing key so the
project remains buildable during development.

Create `android/key.properties` with:

```properties
storePassword=your-keystore-password
keyPassword=your-key-password
keyAlias=upload
storeFile=/absolute/path/to/upload-keystore.jks
```

Then build the upload bundle with:

```bash
flutter build appbundle
```

PDF export opens the system save dialog. JPGs are written to Pictures through MediaStore on Android 10 and newer. On earlier versions, choose a destination folder in the system picker. Scans and drafts are stored locally and excluded from Android backup and transfer.
