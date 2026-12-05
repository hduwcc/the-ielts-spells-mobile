# Screen integration tests

Restore dependencies with `flutter pub get`.

On an Android emulator or connected QA device:

```
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/learning_flows_test.dart -d <device-id>
```

For browser execution, start a ChromeDriver compatible with Chrome on port 4444:

```
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/learning_flows_test.dart -d web-server
```

`INTEGRATION_RESULTS_DIR` controls where the driver writes screenshots and
per-case results. The tests mount the application's actual login, registration
and story-library screens and exercise navigation, validation and local assets.
They deliberately do not initialize production authentication or remote APIs.
Browser results certify Flutter web screen behavior, not Android/iOS plugins,
microphone recording or backend persistence. Native execution needs a QA device.
If ChromeDriver targets a separate Chrome for Testing installation, also pass
`--chrome-binary=<path-to-matching-chrome>` to `flutter drive`.

The existing flutter_test suite remains in place. These integration tests add
screen flows rather than replacing unit/widget tests.

The Android project now includes its missing Gradle wrapper and plugin versions
(Gradle 8.14, AGP 8.11.1, Kotlin 2.2.20). It uses the installed Flutter SDK's
compile SDK and minimum SDK (36 and 24 in the verified environment), with
AndroidX enabled. The application ID and target SDK 34 remain unchanged.
The existing record 5 API is retained. record_linux is pinned to 1.3.1 because
the older Linux implementation selected by record 5 fails Dart IO compilation
with record_platform_interface >=1.5, including Android builds.
The missing Android launch/normal themes are restored with platform defaults.
The launcher icon reuses the existing web app icon.
The missing MainActivity uses the standard FlutterActivity entry point.
