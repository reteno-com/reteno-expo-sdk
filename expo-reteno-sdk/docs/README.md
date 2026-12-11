# Expo SDK Setup

### Getting started with Reteno SDK for Expo

## Overview

`expo-reteno-sdk` is an Expo module for Reteno mobile engagement features.

##### The SDK supports:

- Expo SDK 54–58 (`expo` `>=54.0.0 <59.0.0`); use the latest available patch release within the selected Expo SDK major. Expo SDK 51–53 are not supported by 3.x — stay on `expo-reteno-sdk` 2.x for them
- Expo development builds or standalone native builds (Expo Go is not supported)
- iOS 15.1 or later (module minimum; Expo SDK 56 and newer require iOS 16.4, see Compatibility)
- Android: Reteno functionality is available on Android 8.0 (API 26) and newer; the app itself can keep Expo's default `minSdkVersion`

##### Native SDK versions in `expo-reteno-sdk` `v3.0.0`:

- Reteno Android SDK 2.12.1
- Reteno iOS SDK 2.7.7

## Compatibility

| expo-reteno-sdk | Expo SDK |
|---|---|
| 3.x | 54 – 58 |
| 2.x | 51 – 54 (maintenance branch `v2.x`) |

Expo SDK 51–53 are not supported by 3.x: compatibility with the current native templates and config-plugin integration could not be reliably guaranteed. Stay on 2.x for them.

Use the latest available patch release within your Expo SDK major.

Minimum iOS: 15.1 on Expo SDK 54–55, 16.4 on Expo SDK 56 and newer. Use the Xcode version required by your Expo SDK (see the Expo SDK reference).

Expo SDK 54 support is compatibility-only and depends on a toolchain compatible with React Native 0.81. Expo SDK 54 is the last release that allows Legacy Architecture (`newArchEnabled: false`); Expo 55+ is New Architecture only.

**Legacy Architecture on Expo 54.** The plugin and native module work on Legacy (verified: prebuild and Android build). The iOS Legacy build compiles React Native 0.81 dependencies from source, and on Xcode 26.6 the `fmt` pod fails to compile (`consteval` errors). This comes from React Native / Xcode compatibility, not from this SDK: the same failure occurs with `expo-reteno-sdk` 2.5.4 on a clean Expo 54 project. Use an Xcode version compatible with RN 0.81 or New Architecture.

## Getting started with Reteno SDK / Setup guide

- [iOS](./ios.md)
- [Android](./android.md)

## Guides

- [Push notifications](./push-notifications.md)
- [Action buttons](./action-buttons.md)
- [In-app messages](./in-app-messages.md)
- [App Inbox](./app-inbox.md)
- [Tracking user information](./user-information.md)
- [Tracking user behaviour](./user-behaviour.md)
- [App lifecycle events](./app-lifecycle-events.md)
- [Ecommerce activity tracking](./ecommerce.md)
- [Recommendations](./recommendations.md)
- [Troubleshooting](./troubleshooting.md)
- [API reference](./api.md)

## Initialization in v2.0.0

`expo-reteno-sdk` v2.0.0 and later support two initialization paths:

- Set `sdkAccessToken` in the platform plugin config to initialize automatically with default options.
- Omit `sdkAccessToken` and call `Reteno.initialize()` from JavaScript to control debug mode, lifecycle tracking, session duration, initial in-app pause state, and iOS device token handling.

Do not combine the two paths. If `sdkAccessToken` is set, the SDK initializes before JavaScript runs and a later `Reteno.initialize()` call is a no-op.

##### License

Reteno Expo SDK is released under the MIT license.
