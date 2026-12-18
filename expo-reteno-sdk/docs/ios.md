# iOS

### Getting started with Reteno SDK for iOS in Expo

## Setting up SDK

Follow this guide to integrate Reteno into an Expo app.

### Step 1: Install package

Using `yarn`:

```sh
yarn add expo-reteno-sdk
```

or `npm`:

```sh
npm i expo-reteno-sdk
```

### Step 2: Configure plugin in `app.json`

Choose one initialization path.

#### Path A: Automatic initialization

Set `ios.sdkAccessToken` to initialize automatically with default options:

```json
{
  "expo": {
    "plugins": [
      [
        "expo-reteno-sdk",
        {
          "ios": {
            "sdkAccessToken": "YOUR_SDK_ACCESS_KEY",
            "mode": "production",
            "notificationService": "apns",
            "devTeam": "XXXXXXXXXX",
            "appGroups": ["group.com.your.bundleid.reteno-local-storage"],
            "config": {
              "isDebugMode": false
            }
          }
        }
      ]
    ]
  }
}
```

> If `sdkAccessToken` is set, a later `Reteno.initialize()` call is a no-op. Use Path B when you need runtime initialization options.

#### Path B: JavaScript-controlled initialization

Omit `ios.sdkAccessToken` from the plugin config:

```json
{
  "expo": {
    "plugins": [
      [
        "expo-reteno-sdk",
        {
          "ios": {
            "mode": "production",
            "notificationService": "apns",
            "devTeam": "XXXXXXXXXX",
            "appGroups": ["group.com.your.bundleid.reteno-local-storage"]
          }
        }
      ]
    ]
  }
}
```

Then initialize Reteno once at app startup:

```ts
import Reteno from 'expo-reteno-sdk';

await Reteno.initialize({
  apiKey: 'YOUR_SDK_ACCESS_KEY',
  isDebugMode: false,
  lifecycleTrackingOptions: 'ALL',
  sessionDurationSeconds: 30,
  pauseInAppMessages: false,
  iosDeviceTokenHandlingMode: 'automatic',
});
```

### Step 3: Run Expo prebuild and install pods

```sh
npx expo prebuild --platform ios
npx pod-install
```

The plugin configures early Reteno delegate registration, Notification Service Extension target, entitlements, and App Groups. With Path A, it also adds the SDK access key to `Info.plist`.

It also creates **Notification Content Extension** (`NotificationContentExtension`) for rich push UI (carousel/content rendering).

The plugin is idempotent: running `expo prebuild` again without `--clean` reuses the existing `NotificationServiceExtension` and `NotificationContentExtension` targets and does not append duplicate target blocks to the `Podfile`. If an older plugin version already created duplicate blocks, remove the extra copies once before running prebuild again.

After upgrading from 2.x to 3.0.0, run `npx expo prebuild --clean` once. The plugin supports both the classic AppDelegate template and the scene-based template (SceneDelegate), and fails with a clear error if an expected AppDelegate anchor is missing instead of skipping silently. Extension targets use the same iOS deployment target as the app.

### Step 4: Open Xcode project and verify capabilities

Open `ios/<YourApp>.xcworkspace` in Xcode.

For your main app target:

- Go to `Signing & Capabilities`
- Add `Push Notifications`
- Ensure `App Groups` capability is enabled

> Screenshots for this step are available in the hosted guide: https://docs.reteno.com/reference/expo-ios-sdk-setup

### Step 5: Development build required

Run iOS app with native build:

```sh
npx expo run:ios
```

`expo-reteno-sdk` is not supported in Expo Go.

## Use with `expo-notifications`

Starting with v3.1.0, when Expo's notification delegate is installed at launch, Reteno wraps it so foreground events and taps reach both SDKs. Reteno controls foreground presentation for its own pushes, and Expo's `setNotificationHandler` controls presentation for service pushes.

The forwarder recognizes Expo's delegate. If another SDK owns the delegate, `Reteno.registerForRemoteNotifications()` can still replace it after permission is granted. See [Push notifications](./push-notifications.md#use-with-expo-notifications) for setup and listener behavior.

## EAS Build (important for iOS extensions)

If you build with **EAS Build** (managed credentials), define iOS app extensions in Expo config.
Without this block, extension signing/provisioning may fail in cloud build.

Add to `app.json` / `app.config`:

```json
{
  "expo": {
    "extra": {
      "eas": {
        "build": {
          "experimental": {
            "ios": {
              "appExtensions": [
                {
                  "targetName": "NotificationServiceExtension",
                  "bundleIdentifier": "com.your.bundle.NotificationServiceExtension",
                  "entitlements": {
                    "com.apple.security.application-groups": [
                      "group.com.your.bundle.reteno-local-storage"
                    ]
                  }
                },
                {
                  "targetName": "NotificationContentExtension",
                  "bundleIdentifier": "com.your.bundle.NotificationContentExtension",
                  "entitlements": {
                    "com.apple.security.application-groups": [
                      "group.com.your.bundle.reteno-local-storage"
                    ]
                  }
                }
              ]
            }
          }
        }
      }
    }
  }
}
```

Replace `com.your.bundle` with your real iOS bundle identifier.

References:

- Expo iOS app extensions: https://docs.expo.dev/build-reference/app-extensions/
- Expo managed credentials: https://docs.expo.dev/app-signing/managed-credentials/

### Optional: Firebase on iOS

If you use FCM on iOS:

- set `notificationService` to `"firebase"`
- set `ios.googleServicesFile` to your `GoogleService-Info.plist` in the Expo config (see Firebase integration below)
- the SDK forwards the Firebase token to Reteno automatically; call `Reteno.setDeviceToken(token)` only if Firebase Messaging is not available at runtime

## Plugin props

| Prop | Type | Required | Description |
|------|------|----------|-------------|
| `sdkAccessToken` | `string` | No | SDK access key for automatic initialization. Omit it to initialize from JavaScript. |
| `mode` | `"development"` \| `"production"` | Yes | APS environment. Use `"development"` for debug/simulator builds, `"production"` for App Store/TestFlight |
| `notificationService` | `"apns"` \| `"firebase"` | Yes | Push delivery provider |
| `devTeam` | `string` | No | Apple Development Team ID (10-character string from Apple Developer portal) |
| `appGroups` | `string[]` | Yes | App Group identifiers (e.g. `["group.com.your.bundleid.reteno-local-storage"]`) |
| `deploymentTarget` | `string` | No | iOS deployment target for Notification Service Extension. Resolution order: this prop, then the app's iOS deployment target (e.g. 15.1 on Expo 54/55, 16.4 on Expo 56+), then the fallback `"15.1"` |
| `nseFilepath` | `string` | No | Path to a custom `NotificationService.swift` file |
| `config.isDebugMode` | `boolean` | No | Enable SDK debug logging. Only applies when `sdkAccessToken` is set (Path A). Writes `RetenoIsDebugMode` to `Info.plist`. |

## Firebase integration

If you use Firebase Cloud Messaging instead of APNs directly:

### 1. Install Firebase package

```bash
yarn add @react-native-firebase/app @react-native-firebase/messaging
```

### 2. Set `notificationService` to `"firebase"` in `app.json`

```json
{
  "ios": {
    "mode": "production",
    "notificationService": "firebase",
    "devTeam": "XXXXXXXXXX",
    "appGroups": ["group.com.your.bundleid.reteno-local-storage"]
  }
}
```

### 3. Run prebuild and pod install

```bash
npx expo prebuild --platform ios
npx pod-install
```

The plugin automatically adds Firebase modular headers to your `Podfile` (in a single generated block) and configures `MessagingDelegate` in `AppDelegate.swift`. If you switch `notificationService` back to `"apns"`, the Firebase block is removed on the next prebuild.

### 4. Add `GoogleService-Info.plist`

Download `GoogleService-Info.plist` from your [Firebase Console](https://console.firebase.google.com/), put it in the project root (next to `app.json`) and reference it in your Expo config:

```json
{
  "expo": {
    "ios": {
      "bundleIdentifier": "com.your.bundleid",
      "googleServicesFile": "./GoogleService-Info.plist"
    }
  }
}
```

Expo copies the file into the native project and adds it to the app target during prebuild, so the setup survives `npx expo prebuild --clean`. Do not commit the file if your repository is public; provide it from CI secret storage or EAS file environment variables.

Only in a bare/native project that is not regenerated by prebuild: add the file to the main app target in Xcode manually.

### 5. Initialize Reteno with manual token handling

When using JavaScript-controlled initialization, set `iosDeviceTokenHandlingMode` to `"manual"`. The SDK forwards Firebase token updates automatically when Firebase Messaging is available; you can also pass a token explicitly with `setDeviceToken()`.

```ts
import { useEffect } from 'react';
import messaging from '@react-native-firebase/messaging';
import Reteno from 'expo-reteno-sdk';
import { Platform } from 'react-native';

await Reteno.initialize({
  apiKey: 'YOUR_SDK_ACCESS_KEY',
  iosDeviceTokenHandlingMode: 'manual',
});

useEffect(() => {
  if (Platform.OS !== 'ios') return;

  messaging().getToken().then((token) => {
    Reteno.setDeviceToken(token);
  });

  return messaging().onTokenRefresh((token) => {
    Reteno.setDeviceToken(token);
  });
}, []);
```

## Auto-open links

Auto-open link behavior is controlled from JavaScript with `Reteno.setAutoOpenLinks()`. No additional `AppDelegate.swift` setup is required in v2.0.0.

See the [Push notification](./push-notifications.md) guide for the JS-side `setAutoOpenLinks` / `getAutoOpenLinks` API.

### Important

- `mode` is required (`development` for debug/simulator, `production` for TestFlight/App Store).
- `appGroups` is required for proper Reteno storage between app and extension.
