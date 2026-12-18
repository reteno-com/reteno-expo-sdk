# Config plugin tests and fixtures

Maintainer notes for `plugin/__fixtures__` and `plugin/__tests__`. Neither folder is published to npm (see `files` in `package.json`).

## What they are for

The config plugin edits native iOS and Android files produced by `expo prebuild`. Those files differ between Expo SDK versions, so the plugin is tested against real, clean prebuild output of every supported SDK instead of mocks.

- **`__fixtures__/sdk-*`**: a clean `expo prebuild` output (iOS and Android, **without** `expo-reteno-sdk`) for each supported template: `sdk-54`, `sdk-55`, `sdk-56`, `sdk-57`, `sdk-57-scene` (57 with `ios.enableSceneSupport: true`), `sdk-58`. Each folder holds only the files the plugin touches (`AppDelegate.swift`, `Podfile`, `project.pbxproj`, `Info.plist`, entitlements, Gradle files, `AndroidManifest.xml`, `app.json`). They are blank templates with placeholder names (`fixture`, `com.example.fixture`) and no credentials.
- **`__fixtures__/VERSIONS.md`**: how the fixtures were generated and the toolchain values (Kotlin, AGP, minSdk, deployment target, package versions) of each variant.
- **`__fixtures__/ANCHORS.md`**: how many times each text anchor used by the plugin (`@main`, `super.application(...)`, `factory.startReactNative(`, `reactNativeFactory = factory`, Gradle blocks) matches in each fixture. Use it to see which anchors a new template breaks.
- **`__tests__/fixtures.test.js`**: runs the **compiled** plugin (`plugin/build`) through Expo's mod compiler against a temporary copy of every fixture and checks:
  - the init code lands in the right place in both classic and scene-based AppDelegate templates;
  - idempotency (repeated `prebuild --no-clean` changes nothing);
  - reversibility (APNs → Firebase → APNs leaves no Firebase leftovers);
  - Android: only the manifest changes, Gradle files are untouched, a missing `android.googleServicesFile` only warns;
  - a missing AppDelegate anchor fails with a clear error.

- **`__tests__/module-integration.test.js`**: static checks for the native-module part of the `expo-notifications` coexistence feature (3.1.0): the iOS launch subscriber is registered in `expo-module.config.json` and implemented, `registerForRemoteNotifications` restores the forwarder, the Android consumer ProGuard rules exist, are wired in `android/build.gradle`, are listed in the npm `files` and cover the members reflected by `ExpoNotificationsBridge`, and every fixture `AppDelegate` is an `ExpoAppDelegate` that calls `super.application(didFinishLaunching…)` (this is what dispatches the launch subscriber). It does not replace on-device checks.

`src/__tests__` is currently empty (there are no unit tests for the JS API).

## Running

```sh
cd expo-reteno-sdk
npm run test:plugin   # compiles the plugin, then runs node --test plugin/__tests__/*.test.js
```

Run it after every change in `plugin/src`. The tests import `plugin/build`, so a stale build gives stale results (`test:plugin` rebuilds it first).

## TestApp push modes

From `TestApp`, choose a mode before building:

```sh
npm run prebuild:reteno                 # Reteno-only native build for routine tests
npm run prebuild:coexistence            # Reteno + expo-notifications for coexistence tests
```

Both commands regenerate the native projects with `expo prebuild --clean`. Pass `-- --platform ios` or `-- --platform android` to regenerate just one platform. The mode is baked into the generated `ios/` and `android/` projects: `npm run ios` / `npm run android` build whichever mode was prebuilt last, so run the matching `prebuild:*` command again to switch. The `restart:*` and `*:testflight` scripts always prebuild the Reteno-only mode.

Then rebuild with `npm run ios` or `npm run android`. The Reteno-only mode excludes `expo-notifications` from native autolinking. The coexistence screen is available when the rebuilt app includes the native module.

For an Android tester APK, run `npm run android:apk` for Reteno-only or `npm run android:apk:coexistence` for Reteno + Expo Notifications. Each mode runs the matching Android prebuild and then `assembleRelease`. Both write to `android/app/build/outputs/apk/release/app-release.apk`, so save the first APK before building the other.

## Adding a new Expo SDK

1. Create a clean project: `create-expo-app --template blank-typescript@sdk-<N> --no-install`, install, pin `expo` to the latest patch of that SDK.
2. Set `name`/`slug` to `fixture`, `ios.bundleIdentifier` and `android.package` to `com.example.fixture`, then `npx expo prebuild --no-install --platform all` **without** the Reteno plugin.
3. Copy the files listed above into `__fixtures__/sdk-<N>` (add a `-scene` variant if the template differs with `enableSceneSupport`). Do not copy `google-services.json`, `GoogleService-Info.plist`, SDK keys or build output.
4. Update `VERSIONS.md` and `ANCHORS.md`, then run `npm run test:plugin`. The test picks up every `sdk-*` folder automatically.
5. A fixture test passing does not replace a real build: also run Debug build and a runtime check in the demo app (`TestApp`) on that SDK.
