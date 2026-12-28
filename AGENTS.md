# Repository Guidelines

## Project Structure

DocScanner is an Android-first, offline Flutter app. `lib/main.dart` initializes storage and Riverpod, and `lib/app/` defines the app shell. Feature screens, widgets, and view models live under `lib/features/<feature>/presentation/`. Keep scan models, session persistence, and image and PDF processing in `lib/data/`. Shared widgets live in `lib/shared/widgets/`, and themes, utilities, and channel constants live in `lib/core/`.

The source icon is in `lib/assets/`. Platform runners and launcher assets live in their respective platform directories. Android’s OpenCV edge detection and perspective correction live under `android/app/src/main/kotlin/com/devhoppers/docscanner/`.

## Build and Development

Use a Flutter SDK with Dart 3.11 or newer in the 3.x series, as specified in `pubspec.yaml`. Run these commands from the repository root.

- `flutter pub get` installs dependencies.
- `flutter run -d <device-id>` runs the app on the selected device. Use `flutter devices` to find its ID.
- `flutter analyze` runs static analysis with the configured Flutter lints.
- `flutter build appbundle` produces the Android release bundle. Follow the README for signing and keep `android/key.properties` and keystores out of Git.

## Coding Style

Use two-space indentation in Dart and four-space indentation in Kotlin. Run `dart format` on changed Dart files. Use `snake_case.dart` for Dart filenames, `UpperCamelCase` for types, and `lowerCamelCase` for variables and methods. Keep Dart and Kotlin method-channel names and payloads in sync.

## Testing

The repository has placeholder XCTest targets under `ios/RunnerTests/` and `macos/RunnerTests/`. Add Flutter unit and widget tests under `test/` as `*_test.dart` files using `flutter_test`, then run `flutter test`. The project has no configured coverage threshold. For scanner changes, verify affected flows on an Android device, including capture, crop, session persistence after restart, and PDF export as applicable.

## Commits and Pull Requests

Git history uses short, unprefixed subjects such as `fixes`. Keep subjects brief and name the behavior that changed. In pull requests, summarize the change, record verification steps and the device used if applicable, link related issues when available, and include screenshots for visible changes.
