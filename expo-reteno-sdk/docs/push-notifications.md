# Push notification

## Initialize the SDK

When using JavaScript-controlled initialization, call `initialize()` before registering listeners or requesting push notifications:

```ts
import Reteno from 'expo-reteno-sdk';

await Reteno.initialize('YOUR_SDK_ACCESS_KEY');
```

Skip this call if `sdkAccessToken` is set in the platform plugin config, because that enables automatic initialization.

## Register for push notifications

Call `registerForRemoteNotifications()` once at app startup:

```ts
import { useEffect } from 'react';
import Reteno from 'expo-reteno-sdk';

useEffect(() => {
  Reteno.registerForRemoteNotifications();
}, []);
```

## Use with `expo-notifications`

> Available since `expo-reteno-sdk` `v3.1.0`.

If your app already handles its own pushes (for example payment or access notifications) with `expo-notifications`, both libraries can run side by side. Keep calling `Reteno.registerForRemoteNotifications()` as described above; keep your `expo-notifications` listeners and `setNotificationHandler`.

**iOS.** `UNUserNotificationCenter` has a single delegate. When `expo-notifications` owns it at launch, the SDK installs a forwarding delegate that passes events to both Reteno and Expo:

- taps and foreground events for your own pushes still reach `expo-notifications`;
- for Reteno pushes (payload contains a string `es_interaction_id`) Reteno decides how the push is presented in the foreground, and Expo listeners still receive the event;
- for other pushes your `setNotificationHandler` decides how they are presented. The Reteno JS callbacks `setOnRetenoPushReceivedListener` and `setOnRetenoPushClickedListener` can also fire for them.

Compatibility is guaranteed only for the delegate of `expo-notifications`; the forwarder wraps nothing else. If another library owns the `UNUserNotificationCenter` delegate, `Reteno.registerForRemoteNotifications()` still replaces it once permission is granted, as in 3.0.0.

**Android.** `RetenoMessagingService` receives all FCM messages and always processes them first. Reteno pushes are displayed by Reteno only. Other pushes also fire `reteno-custom-push-received` and are forwarded to `expo-notifications`, together with token refreshes, so `addPushTokenListener` keeps working. `expo-notifications` is optional; without it nothing changes.

## Get initial notification

When your app is launched by clicking a Reteno push notification, read the launch payload with `getInitialNotification()`. On iOS, this also covers a notification click received during native startup before JavaScript subscribed to click events.

The method returns the Reteno payload or `null`. On Android, launch intent extras from other integrations, such as Branch links, are ignored and do not appear as an initial Reteno notification. Call the method once during app startup; on iOS the stored response is consumed by the first call.

```ts
import { useEffect } from 'react';
import { Alert } from 'react-native';
import Reteno from 'expo-reteno-sdk';

useEffect(() => {
  Reteno.getInitialNotification().then((data) => {
    if (data) {
      Alert.alert('getInitialNotification', JSON.stringify(data));
    }
  });
}, []);
```

Use `setOnRetenoPushClickedListener` below for notification clicks received after the listener is registered. If both callbacks can initiate navigation, deduplicate the interaction before navigating.

## Distinguish Push Links from In-App Links

> Available since `expo-reteno-sdk` `v2.5.0`.

`onInAppMessageCustomDataHandler` includes the semantic origin of a link interaction in `source`:

```ts
const linkListener = Reteno.onInAppMessageCustomDataHandler((event) => {
  if (event.source === 'pushNotification') {
    console.log('Push link', event.url);
  } else if (event.source === 'inAppMessage') {
    console.log('In-app link', event.url);
  }
});
```

The optional values are `pushNotification` and `inAppMessage`. `pushNotification` is emitted on iOS only: on Android, push links are opened by the native Reteno SDK and are not delivered to this handler. Do not use `inapp_source` for this decision: that Android-only field describes how an in-app message was displayed (`DISPLAY_RULES` or `PUSH_NOTIFICATION`), not where the link interaction originated.

Keep `getInitialNotification()` as the source of the startup push payload, including iOS clicks received before the JavaScript click listener is registered. If both callbacks can initiate navigation in your app, deduplicate the interaction before navigating.

## Listen for new push notifications while app is active

To listen to pushes in foreground, use `setOnRetenoPushReceivedListener`:

```ts
import { useEffect } from 'react';
import { Alert } from 'react-native';
import Reteno from 'expo-reteno-sdk';

useEffect(() => {
  const pushListener = Reteno.setOnRetenoPushReceivedListener((event) => {
    Alert.alert('onRetenoPushReceived', event ? JSON.stringify(event) : 'null');
  });

  return () => pushListener.remove();
}, []);
```

## Listen for Push Notification Clicks

To handle notification clicks, use `setOnRetenoPushClickedListener`:

```ts
import { useEffect } from 'react';
import { Alert } from 'react-native';
import Reteno from 'expo-reteno-sdk';

useEffect(() => {
  const pushClickListener = Reteno.setOnRetenoPushClickedListener((event) => {
    Alert.alert('onRetenoPushClicked', event ? JSON.stringify(event) : 'null');
  });

  return () => pushClickListener.remove();
}, []);
```

## iOS Action Buttons

For iOS push action buttons, use `setOnRetenoPushButtonClickedListener`:

```ts
import { useEffect } from 'react';
import { Platform } from 'react-native';
import Reteno from 'expo-reteno-sdk';

useEffect(() => {
  if (Platform.OS !== 'ios') return;

  const listener = Reteno.setOnRetenoPushButtonClickedListener((event) => {
    console.log('onRetenoPushButtonClicked', event);
  });

  return () => listener.remove();
}, []);
```

## Set device token manually

Use `setDeviceToken()` when managing the iOS FCM/APNs token manually:

```ts
const result = await Reteno.setDeviceToken(token);
```

The method returns `Promise<boolean>`. On Android it resolves successfully without changing the token because token handling is performed by the native Firebase messaging service.

## Listen for Push Notification Dismissed (Android only)

To handle when a user dismisses a push notification, use `setOnRetenoPushDismissedListener`:

```ts
import { useEffect } from 'react';
import { Platform } from 'react-native';
import Reteno from 'expo-reteno-sdk';

useEffect(() => {
  if (Platform.OS !== 'android') return;

  const listener = Reteno.setOnRetenoPushDismissedListener((event) => {
    console.log('onRetenoPushDismissed', event);
  });

  return () => listener?.remove();
}, []);
```

## Listen for Custom / Silent Push Data (Android only)

To receive custom or silent push payloads, use `setOnRetenoCustomPushDataListener`:

```ts
import { useEffect } from 'react';
import { Platform } from 'react-native';
import Reteno from 'expo-reteno-sdk';

useEffect(() => {
  if (Platform.OS !== 'android') return;

  const listener = Reteno.setOnRetenoCustomPushDataListener((event) => {
    console.log('onRetenoCustomPushReceived', event);
  });

  return () => listener?.remove();
}, []);
```

## Notification Permission (Android only)

Request notification permission at runtime and check its status:

```ts
import { Platform } from 'react-native';
import Reteno from 'expo-reteno-sdk';

// Request permission
if (Platform.OS === 'android') {
  const isGranted = await Reteno.requestNotificationPermission();
  console.log('Permission granted:', isGranted);
}

// Check current status
if (Platform.OS === 'android') {
  const status = await Reteno.getNotificationPermissionStatus();
  // status: 'ALLOWED' | 'DENIED' | 'PERMANENTLY_DENIED' | null
  console.log('Permission status:', status);
}
```

## Group notifications (Android only)

> Requires Reteno Android SDK 2.10.0 or newer (bundled since `expo-reteno-sdk` `v2.2.0`).

Notifications can be grouped by a value in the push payload or by a constant group ID. The rule is persisted natively and restored before JavaScript starts, so it also applies to notifications received while the app is not running.

```ts
import Reteno from 'expo-reteno-sdk';

// Group by a payload value, e.g. all pushes for the same chat
await Reteno.setNotificationGroupingRule({ payloadKey: 'chatId' });

// Group under a constant ID, regardless of payload
await Reteno.setNotificationGroupingRule({ groupId: 'messages' });

// Also show the collapsed "N new notifications" summary row Android displays
// when it stacks the group
await Reteno.setNotificationGroupingRule({ groupId: 'messages', showSummary: true });

// Disable grouping
await Reteno.setNotificationGroupingRule(null);
```

The rule must contain exactly one non-empty `payloadKey` or `groupId`.

### Summary notification (`showSummary`)

> Requires `expo-reteno-sdk` `v2.3.0` or newer.

Pass `showSummary: true` to also get the collapsed "N new notifications" row Android shows when it stacks a group. The SDK creates and maintains this summary notification for you natively — no native code or manual `NotificationCompat` setup needed. It:

- creates a dedicated `reteno_group_summary` notification channel (Android 8.0+),
- posts/updates the summary once at least two notifications share a group, using the fixed text "New notifications" / "You have N new notifications" (not currently customizable),
- removes the summary once fewer than two grouped notifications remain, e.g. after the user dismisses one down to a single leftover,
- automatically clears any existing summary if you call `setNotificationGroupingRule` again with a different `payloadKey`/`groupId`.

Requires Android 6.0 (API 23) or higher — on older devices the call still resolves successfully and grouping still applies, but no summary is shown. Like any notification, posting the summary also requires the `POST_NOTIFICATIONS` runtime permission on Android 13+ (see [Notification Permission (Android only)](#notification-permission-android-only) above); if it isn't granted, the summary is silently skipped until permission is granted and the next push arrives.

> **Upgrading from a manual summary implementation?** Earlier versions of this guide showed how to
> post the summary yourself from `MainApplication.kt` using
> `RetenoNotificationGroupingRuleProvider.resolveGroup(...)`. That helper is no longer part of the
> public API in `v2.3.0` — delete that native code and pass `showSummary: true` instead.

## Auto-open links behavior

Use these methods to control whether SDK opens links from push/in-app automatically:

```ts
import Reteno from 'expo-reteno-sdk';

await Reteno.setAutoOpenLinks(true); // enable
const isEnabled = await Reteno.getAutoOpenLinks();
console.log('Auto-open links:', isEnabled);
```

Default value:

- iOS: `true`
- Android: `true` (before `expo-reteno-sdk` `v2.5.0` the Android default was `false`)

On Android, this setting controls in-app links with custom data handled by the
Expo receiver. Push links and URL-only in-app actions are handled directly by
the native Reteno SDK and are not affected by this setting.

## Important for Expo

- `expo-reteno-sdk` requires a development build or bare app.
- Expo Go is not supported for push features using native module integration.
