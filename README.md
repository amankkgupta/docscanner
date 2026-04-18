# DocScanner

Offline document scanner built with Flutter.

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

The app saves exports through Android MediaStore, so it does not request the
high-risk `MANAGE_EXTERNAL_STORAGE` permission.
