# Troubleshooting

## General

### Plugin throws "You are trying to setup RetenoSDK without any props"

The plugin requires a configuration object. You can configure only the platform you need.

```json
[
  "expo-reteno-sdk",
  {
    "ios": {
      "mode": "production",
      "notificationService": "apns",
      "appGroups": ["group.com.your.bundleid.reteno-local-storage"]
    },
    "android": {
      "sdkAccessToken": "..."
    }
  }
]
```

### Runtime initialization options are ignored

If `sdkAccessToken` is set in the platform plugin config, the SDK initializes automatically before JavaScript runs. A later `Reteno.initialize()` call is a no-op.

**`isDebugMode`** can be enabled in Path A without switching to JavaScript initialization — use `config.isDebugMode` in the plugin config alongside `sdkAccessToken`:

```json
{
  "android": { "sdkAccessToken": "YOUR_KEY", "config": { "isDebugMode": true } },
  "ios":     { "sdkAccessToken": "YOUR_KEY", "config": { "isDebugMode": true }, "mode": "...", "notificationService": "...", "appGroups": ["..."] }
}
```

To apply `lifecycleTrackingOptions`, `sessionDurationSeconds`, `pauseInAppMessages`, or `iosDeviceTokenHandlingMode`, remove `sdkAccessToken` from that platform's plugin config, run `npx expo prebuild --clean`, and initialize from JavaScript:

```ts
await Reteno.initialize({
  apiKey: 'YOUR_SDK_ACCESS_KEY',
  lifecycleTrackingOptions: 'ALL',
  sessionDurationSeconds: 30,
});
```

### Plugin changes not applied after updating SDK or plugin props

If native code does not reflect your latest `app.json` config after updating `expo-reteno-sdk`, run prebuild with `--clean` to regenerate native projects from scratch:

```bash
npx expo prebuild --clean
```

This removes `ios/` and `android/` folders and recreates them. Make sure any manual native changes are backed up or managed via config plugins.

### SDK does not work in Expo Go

`expo-reteno-sdk` uses native modules and cannot run in Expo Go.
Use development build or bare workflow.

```bash
npx expo run:ios
# or
npx expo run:android
```

## iOS

### EAS Build fails on iOS extension signing/provisioning

If cloud build fails for `NotificationServiceExtension` / `NotificationContentExtension`, add `extra.eas.build.experimental.ios.appExtensions` to Expo config (for both targets).

See setup section:

- `docs/ios.md` -> **EAS Build (important for iOS extensions)**

Expo references:

- https://docs.expo.dev/build-reference/app-extensions/
- https://docs.expo.dev/app-signing/managed-credentials/

### Build fails: Missing required `mode` key

`mode` is required in iOS plugin config:

```json
"ios": {
  "mode": "production",
  "notificationService": "apns",
  "appGroups": ["group.com.your.bundleid.reteno-local-storage"]
}
```

Use `development` for debug/simulator, `production` for TestFlight/App Store.

See [iOS setup](./ios.md) for the full list of required and optional props.

### Push notifications or in-app messages do not work

If `sdkAccessToken` is omitted from the iOS plugin config, call `Reteno.initialize({ apiKey: '...' })` once at app startup before registering listeners.

### Push notifications not received on device

1. Enable **Push Notifications** capability in Xcode.
2. Verify `mode` matches current build type.
3. Ensure `Reteno.registerForRemoteNotifications()` is called at app startup.

### `NotificationServiceExtension` already exists warning

`NotificationServiceExtension already exists in project. Skipping...` during prebuild is expected if extension already exists.

### Development Team not set, code signing fails

Set `devTeam` with your Apple Team ID:

```json
"ios": {
  "devTeam": "XXXXXXXXXX"
}
```

### Firebase on iOS: build errors with modular headers

If using `notificationService: "firebase"`, run:

```bash
cd ios && pod install --repo-update
```

### Ecommerce events are not tracked on iOS

Before v2.4.0, the iOS module could silently drop ecommerce products, cart items, and orders because JavaScript numbers — both integer-looking values such as `100` and fractional values such as `9.99` — could arrive as boxed `Double` values that failed the module's `as? Int` / `as? Float` casts. Order statuses were also shifted by one, and `status: 2` (`Delivered`) could crash the app. Upgrade `expo-reteno-sdk` to v2.4.0 or newer and rebuild the iOS app.

Pass `status` as the 0-based `OrderStatus` value: `0` Initialized, `1` InProgress, `2` Delivered, `3` Cancelled. See [Ecommerce](./ecommerce.md).

### `setDeviceToken` on Android

In v2.0.0, `setDeviceToken` is a no-op on Android and resolves successfully. Android token handling is performed by the native Firebase messaging service.

## Android

### Warning: `android.googleServicesFile` is not set

Since v3.0.0 the plugin no longer edits Gradle files. Expo applies the Google Services plugin when `android.googleServicesFile` is configured, which FCM requires:

```json
{
  "expo": {
    "android": {
      "googleServicesFile": "./google-services.json"
    }
  }
}
```

Then run `npx expo prebuild --clean`. If you previously added the Google Services classpath, the `com.google.gms.google-services` plugin or `com.reteno:*` dependencies to Gradle manually (including Kotlin DSL), remove them: Expo and the module provide them now, and duplicates can break the build.

### Reteno does not work on Android 7.1 or lower

Reteno Android SDK artifacts build from API 21, so you do not need to raise `minSdkVersion` to integrate it (Expo 54–58 default is 24). Reteno functionality is available on Android 8.0 (API 26) and newer; on API 24–25 devices the SDK does nothing: the device is not registered as a Reteno contact and receives no Reteno push notifications. This is intentional.

If the app should not be installable on those devices, raise `minSdkVersion` with the `expo-build-properties` plugin (`android.minSdkVersion` is not an Expo config field and is ignored):

```json
{
  "expo": {
    "plugins": [
      [
        "expo-build-properties",
        {
          "android": {
            "minSdkVersion": 26
          }
        }
      ]
    ]
  }
}
```

Then run `npx expo prebuild --clean`.

### Push notifications not received on Android

1. Verify `android.googleServicesFile` points to your `google-services.json` and that you ran `npx expo prebuild --clean` after setting it.
2. Ensure `Reteno.registerForRemoteNotifications()` is called.
3. Verify the automatic `sdkAccessToken` or the `apiKey` passed to `Reteno.initialize()`.

### Push notifications show the default Reteno icon

The Reteno SDK renders its own notifications and reads the icon only from the `com.reteno.notification_icon` and `com.reteno.notification_icon_color` meta-data keys. It ignores the icon configured for Firebase or `expo-notifications`. Set `notificationIcon` and `notificationIconColor` in the Android plugin config and run `npx expo prebuild --clean`:

```json
"android": {
  "notificationIcon": "@drawable/notification_icon",
  "notificationIconColor": "@color/notification_icon_color"
}
```

See [Android → Notification icon](./android.md#notification-icon).

### Push events not tracked on Android after upgrading to v2.0.0

v2.0.0 adds an updated FCM messaging service and manifest configuration. Regenerate the native project after upgrading:

```bash
npx expo prebuild --clean
```

This regenerates the native Android project with the updated manifest configuration.

## Pushes sent by the app itself stop arriving next to Reteno

Symptoms: with `expo-notifications` installed, taps on your own pushes no longer reach its listeners (iOS), or your own pushes disappear while the app is open (Android).

- Update to `expo-reteno-sdk` 3.1.0 or later. It forwards notification events to `expo-notifications` on both platforms (see [Use with `expo-notifications`](./push-notifications.md#use-with-expo-notifications)).
- iOS: only the delegate of `expo-notifications` is wrapped. If another library installs its own `UNUserNotificationCenter` delegate, it still conflicts with Reteno's.
- Android: if another Firebase Messaging service with the same priority is present (for example `@react-native-firebase/messaging`), check the merged manifest to see which service Firebase selects.
