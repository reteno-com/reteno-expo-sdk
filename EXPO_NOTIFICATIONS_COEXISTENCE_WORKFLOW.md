# Workflow: coexistence of `expo-reteno-sdk` with `expo-notifications` (iOS + Android)

Status: **implemented, compiles on both platforms, not yet verified on a device**.

Implementation status:

| Step (section 5) | State |
|---|---|
| Android: `RetenoMessagingService`, `ExpoNotificationsBridge`, `consumer-rules.pro` | Done. `compileDebugKotlin` passes in `TestApp` (Expo 58) |
| iOS: `RetenoNotificationForwarder`, `RetenoNotificationsAppDelegateSubscriber`, `appDelegateSubscribers` entry, `registerForRemoteNotifications` restore | Done. `xcodebuild` of the `ExpoRetenoSdk` pod passes (simulator, Expo 58) |
| Documentation (`push-notifications.md`, `troubleshooting.md`, `android.md`, `ios.md`) | Done |
| Version bump to 3.1.0 | Done (`package.json` files, `docs/README.md`) |
| `TestApp` with `expo-notifications` (screen, listeners, Reteno-only / coexistence build modes) | Done. Both platforms build in coexistence mode (Expo 58). Reteno-only mode also builds on both platforms (Expo 58): Android `assembleDebug` has no `ExpoFirebaseMessagingService` in the merged manifest, iOS `Podfile.lock` has no `ExpoNotifications`. Re-checked after `npm audit fix` on the root lock files (no major bumps; `expo` 58.1.2 → 58.1.4): Reteno-only `assembleDebug` and simulator arm64 builds pass; after `prebuild:coexistence` both pass again (merged manifest has `ExpoFirebaseMessagingService` and `RetenoMessagingService`; `Podfile.lock` has `ExpoNotifications 58.1.12`). iOS simulator smoke test (`TestApp`, Expo 58, coexistence mode, debug build, `xcrun simctl push`, foreground only): a service push (no `es_interaction_id`) and a Reteno push (string `es_interaction_id`) were both shown and produced `received` and `handleNotification` in the Expo listeners. A tap on each produced `response (tap)` in `expo-notifications`, and Reteno's click callback received both taps (it also fires for the non-Reteno push, as in 3.0.0; backend click tracking was not checked). The unsigned simulator build logs a harmless `expo-notifications` Keychain entitlement error. Not covered by the simulator: APNs delivery, background and cold-start taps, Reteno backend click recording, token registration. Android device smoke test (Pixel 8, Android 16, `TestApp` Expo 58 coexistence debug build, FCM): `getDevicePushTokenAsync()` returned a token and the push-token listener fired; a Reteno push sent from Reteno (test message to the test contact) was shown by the SDK, the tap was recorded in `Push Click Events`, and nothing appeared in the `expo-notifications` log (expected, section 4.1). `adb shell am broadcast` / `am startservice` cannot simulate FCM delivery (the receiver needs `c2dm.permission.SEND`, the service is not exported; `run-as` on the debug build can start the service, but `FirebaseMessagingService` ignores intents that did not come through its internal queue, so no message is processed), so a service push was sent from the Firebase Console (project `reteno-76f34`, test message to the device token, `notification` message without `es_interaction_id`). Results: in the foreground the Expo listeners got `received` and `handleNotification` (the customer's main Android symptom is fixed: the push reaches `expo-notifications` although `RetenoMessagingService` has the higher priority); in the background the system showed the notification and a tap produced `response (tap)` in Expo. Still **not done** on Android: data-only service pushes, display policy for data-only, token rotation (`onNewToken`), R8 release build on a device and a Reteno-side delivery check. Reteno-side delivery recording was not checked. The remaining section 6 scenarios on a device are **not done** |
| TestFlight builds of `TestApp` (two versions) | Scripts ready; **both builds are uploaded to TestFlight** (confirmed by the team; record the build number of each mode here: Reteno-only `___`, coexistence `___`). On-device checks of these builds are **not done**. Reteno-only: `npm run ios:testflight` (its `preios:testflight` hook prebuilds with `RETENO_EXPO_NOTIFICATIONS=0`). Reteno + `expo-notifications`: `npm run ios:testflight:coexistence` (added; prebuilds with `prebuild:coexistence`, then `fastlane beta`, with no `pre` hook so the Reteno-only hook does not overwrite `ios/`). Both use the same bundle id, so only one can be installed on a device. Upload them one after the other and record which TestFlight build number belongs to which mode. Signing needs `TestApp/fastlane/.env` (git-ignored; never commit it or print its keys) |
| Android demo builds of `TestApp` (two versions) | Both release APKs built by the team (`npm run android:apk` for Reteno-only, `npm run android:apk:coexistence` for Reteno + `expo-notifications`) and **handed to testing**. Results are pending; record the tester's findings here. `ANDROID_VERSION`: Reteno-only **1.2.5**, coexistence **1.2.6**. The Android service-push scenarios from section 6.2 (foreground, background, tap, data-only) and token rotation are the ones to confirm on these builds |
| iOS prototype checks on Expo 54/57 (class names, subscriber order, cold start) | Static check of `expo-notifications` 57.0.26 sources done: pod and module name `ExpoNotifications`, so the runtime class is `ExpoNotifications.NotificationCenterManager` (in our allow-list); `NotificationsAppDelegateSubscriber` holds `NotificationCenterManager.shared`, created at subscriber instantiation in `+load`, so Expo takes the empty delegate slot before our subscriber runs; no `chainedDelegate`, as expected for 57. Expo 54 (`EXNotifications`) was checked earlier by an iOS simulator build. Expo 57 build done in a throwaway app (Expo 57.0.34, React Native 0.86.3, `expo-notifications` 57.0.26, New Architecture, SDK from `npm pack` tarball, placeholder access key, `apns` mode): `pod install` resolves `ExpoNotifications 57.0.26` + `ExpoRetenoSdk 3.1.0`, iOS simulator arm64 `BUILD SUCCEEDED`. The app launched on the simulator without a crash, and the log has no `NotificationCenterManager encountered already present delegate` message (Expo took the empty slot first). That the forwarder wrapped Expo's delegate was not observed directly. **Not done:** the cold-start tap on a device |
| Expo 54 with New Architecture (required): iOS and Android builds in Reteno-only and coexistence modes | Builds done in the temporary app `reteno-expo54-temp` (since deleted) (Expo 54.0.36, React Native 0.81.5, `newArchEnabled: true`): Android debug and R8 release, iOS simulator debug (arm64), in both modes. Reteno-only mode contains no `expo-notifications` native code (`ExpoFirebaseMessagingService` absent from the merged manifest, no `EXNotifications` pod). Launch, forwarder behavior and Reteno push tap on a device are **not verified**. The temporary app was **deleted** after the checks, see section 5, step 6 |
| Expo 54 Android release build with R8 | Done in `reteno-expo54-temp` (deleted afterwards; New Architecture, `assembleRelease`, `android.enableMinifyInReleaseBuilds=true`): `seeds.txt` lists `FirebaseMessagingDelegate`, its `(Context)` constructor, `onMessageReceived`, `onNewToken` and `onDeletedMessages`; `mapping.txt` keeps the class unrenamed. Runtime resolution on a device is **not verified** |
| Dependency audit | `npm audit fix` (no `--force`) run on the root workspace lock files (`package-lock.json`, `yarn.lock`). `TestApp`: 18 → 3 moderate left (`expo` → `@expo/fingerprint`, needs a major `expo` update). SDK: 2 critical and 10 high removed; 1 high (`semver`) and 28 moderate remain, all dev-only (the SDK has no runtime `dependencies`, only peers). `npm run test:plugin` passes (32/32). Lock-file changes are not committed |
| Unit tests for `OnceCompletion` / re-entry guard | Done as a one-off check, **not kept in the repository** (open question 3 resolved). The types were extracted into `ios/RetenoNotificationSupport.swift` (`OnceCompletion`, `ReentryGuard`) with no UserNotifications/Expo dependencies. 9 XCTest cases (exactly-once, concurrent calls, nested same key skipped, different key runs, key released, delegate cycle terminates) passed in a temporary SwiftPM package outside the repository; the tests and the `test_spec` were then removed. The refactored forwarder builds (`ExpoRetenoSdk` pod, simulator arm64). Behavior of the forwarder itself is still verified only on a device |

Target release: **3.1.0** (new, backward-compatible behavior; see "Versioning").
Base version: tag `v3.0.0`. Working branch: `v3.1.0`.

## 1. Context

A customer (Expo, iOS + Android) is integrating the SDK. They send their own service pushes (payment, access) and handle them with `expo-notifications`; these must keep working after the SDK is installed. Their iOS push provider is APNs.

Support request:

- **iOS:** `registerForRemoteNotifications()` makes the SDK the `UNUserNotificationCenter` delegate, so taps on the customer's pushes no longer reach `expo-notifications`.
- **Android:** `RetenoFirebaseMessagingService` does not display a push without `es_interaction_id`; it only sends a custom-push broadcast. The customer's push disappears while the app is open. `onNewToken` is also received only by the SDK.

Conclusion of the analysis: both claims are confirmed by the code, and `3.0.0` does not fix them (between `8f5ccf8` and `v3.0.0` only documentation and plugin tests changed; native code was not touched).

## 2. Root causes (verified in code)

### 2.1 iOS

- `UserNotificationService.registerForRemoteNotifications` ([reteno-ios, UserNotificationService.swift:50-71](../reteno-ios/Reteno/Sources/UserNotifications/UserNotificationService.swift)): after permission is granted it sets `UNUserNotificationCenter.current().delegate = self`. The previous delegate is neither stored nor forwarded to.
- Our call site: [ExpoRetenoSdkModule.swift:300](expo-reteno-sdk/ios/ExpoRetenoSdkModule.swift#L300), without a `userResponse` callback.
- With standard Expo autolinking, `EXAppDelegatesLoader` registers and instantiates the generated AppDelegate subscribers in Objective-C `+load`, before `main` (verified in Expo 54.0.0 and 58.1.2). Creating `NotificationsAppDelegateSubscriber` initializes `NotificationCenterManager.shared`, which takes the empty delegate slot before `didFinishLaunching`. The generated `AppDelegate` then calls `ExpoRetenoSdkModule.delayedStart()` → `Reteno.delayedStart()`. Reteno's startup helper only assigns a delegate if the slot is empty and the app is already registered for remote notifications, so it leaves the installed Expo delegate in place ([UserNotificationService.swift:186-193](../reteno-ios/Reteno/Sources/UserNotifications/UserNotificationService.swift)).
- The `expo-notifications` delegate (`NotificationCenterManager`) feeds its JS listeners. Once it is replaced, they go silent.
- Reteno gets the device token without `registerForRemoteNotifications`: for `notificationService: "apns"` the plugin adds `didRegisterForRemoteNotificationsWithDeviceToken` to `AppDelegate`, which calls `processRemoteNotificationsToken` ([plugin/src/support/constants.ts](expo-reteno-sdk/plugin/src/support/constants.ts), `apns` block).

`expo-notifications` behavior (packages downloaded from npm and read):

| Version | `NotificationCenterManager` |
|---|---|
| 0.32.17 (Expo 54), 57.0.26 | Sets itself as delegate only if there is none. **No** chaining and no public method to take the delegate back |
| 58.1.x | Keeps the previous delegate as `chainedDelegate` and forwards events to it. Has an `@objc` method `installAsNotificationCenterDelegate()` |

Consequence: a solution based on `installAsNotificationCenterDelegate()` works only on 58.1.x.

### 2.2 Android

- Android delivers `MESSAGING_EVENT` to **one** service, chosen by `android:priority`.
- `ExpoFirebaseMessagingService` in `expo-notifications` has `priority="-1"` (checked in 0.32.17, 57.0.26, 58.1.12).
- Our `RetenoMessagingService` ([AndroidManifest.xml](expo-reteno-sdk/android/src/main/AndroidManifest.xml)) uses the default priority (0) and takes precedence over Expo's service. The manifest removes the base Reteno service with `tools:node="remove"`. Other FCM services can affect which service Firebase selects.
- [RetenoMessagingService.kt](expo-reteno-sdk/android/src/main/java/expo/modules/retenosdk/RetenoMessagingService.kt) is empty and everything goes to `RetenoFirebaseMessagingService`.
- `RetenoNotificationService.handleNotification`: without `es_interaction_id` it only runs `sendCustomPushBroadcast`. The push is not displayed and delivery is not recorded.
- Effects: Reteno does not display a non-Reteno push with a `notification` payload in the foreground. Firebase can display it directly in the background. Non-Reteno data-only pushes that reach the Reteno service take the custom broadcast path and bypass Expo's handlers.
- Token: `getDevicePushTokenAsync()` reads the current token directly from Firebase (`FirebaseMessaging.getInstance()`, `PushTokenModule.kt`). Expo's `addPushTokenListener` misses token-rotation notifications because the Expo service does not receive `onNewToken`.
- Note: the statement "there is no conflict on Android" is wrong. The delegate conflict is iOS-specific, but on Android both libraries compete for `MESSAGING_EVENT`.
- `RetenoFirebaseMessagingService` has a `public fun isRetenoMessage(message)` that checks `es_interaction_id`. This is a convenient branching point.

## 3. Can this be done without changing the Reteno iOS/Android SDKs?

**Yes, everything can be done inside `expo-reteno-sdk`.** Basis:

- Android: `RetenoFirebaseMessagingService` is `open`, `onMessageReceived`/`onNewToken` can be overridden, `isRetenoMessage` is public.
- iOS: `Reteno.userNotificationService` publicly conforms to `UNUserNotificationCenterDelegate`, and `registerForRemoteNotifications` has a `userResponse` callback. A custom forwarding delegate is enough.

A cleaner but separate option: chaining inside `UserNotificationService` (iOS SDK) would fix this for every wrapper. It can be proposed to the iOS team; it is not a blocker.

## 4. Solution

### 4.1 Android (`RetenoMessagingService`)

Behavior:

- `onNewToken(token)`: call `super` first, then pass the token to the Expo delegate.
- `onMessageReceived(message)`:
  - Always call `super` first. For a Reteno push, this is the only delivery path. Android's `isRetenoMessage` checks for the presence of `es_interaction_id` using `containsKey`. The iOS parser requires a string value.
  - For a non-Reteno push, also pass it to the Expo delegate. Calling `super` first preserves the JS event `reteno-custom-push-received` ([ExpoRetenoSdkModule.kt:221-226](expo-reteno-sdk/android/src/main/java/expo/modules/retenosdk/ExpoRetenoSdkModule.kt#L221-L226)), including when Expo is absent or fails.
- `onDeletedMessages()`: call `super` first, then notify the Expo delegate.

Access to Expo is through reflection, with no build-time dependency on `expo-notifications`:
- Class `expo.modules.notifications.service.delegates.FirebaseMessagingDelegate`, constructor `(Context)`, methods `onMessageReceived(RemoteMessage)`, `onNewToken(String)`, `onDeletedMessages()`.
- Create once (lazily). If the class is absent, silently skip.
- Cache the first resolution result for the process lifetime, including lookup and construction failures. An unexpected first failure disables Expo forwarding until the process restarts. Invocation failures after a successful resolution leave the cached delegate available for subsequent callbacks.
- Isolate Expo class and method lookup, delegate construction and invocation in `try/catch (Throwable)`. This includes `InvocationTargetException` from reflected constructors or methods. Handle the failure within the optional Expo path, after the Reteno callback has run. Any diagnostic should avoid message payloads and tokens.
- Verified: the same `FirebaseMessagingDelegate` class, the `(Context)` constructor and the three methods exist in `expo-notifications` 0.32.17, 57.0.26 and 58.1.12 (re-check on each supported version before release).
- **R8/ProGuard:** Expo Notifications 57.0.26 and 58.1.12 already apply `-keep class expo.modules.notifications.** {*;}` through `consumerProguardFiles`. Version 0.32.17 (Expo 54) ships that file without wiring it in its Android build. Cover Expo 54 by shipping a narrow `consumer-rules.pro` in our SDK, wired through `consumerProguardFiles`, that keeps the reflected class, its `(Context)` constructor and the three reflected methods. The rule is redundant on the verified 57 and 58 versions. Validate it in a minified Expo 54 release build.
- Token rotation: forward `onNewToken` to the Expo delegate so `addPushTokenListener` keeps working.

Rejected alternative: extending `ExpoFirebaseMessagingService`. It conflicts with extending `RetenoFirebaseMessagingService` (Kotlin allows a single base class).

### 4.2 iOS (forwarding delegate in our module)

Support Expo 54–58 and handle cold-start taps by installing the forwarder from an `ExpoAppDelegateSubscriber` in `application(_:didFinishLaunchingWithOptions:)`. Add the subscriber to `apple.appDelegateSubscribers` in [expo-module.config.json](expo-reteno-sdk/expo-module.config.json). The hook runs after Expo's `+load` subscriber initialization and before launch finishes. With standard autolinking, read the delegate installed by Expo through `UNUserNotificationCenter.current().delegate`. This uses the Expo lifecycle hook and public UserNotifications APIs, without an AppDelegate template edit or a lookup of Expo's public `NotificationCenterManager.shared` singleton.

Design:

1. **Installation and restoration.** Wrap the current delegate during launch **only if it is Expo's `NotificationCenterManager`**, identified by its fully qualified runtime class name: `NSStringFromClass(type(of: delegate))` is one of `EXNotifications.NotificationCenterManager` (pod `EXNotifications`, `expo-notifications` 0.32.17) or `ExpoNotifications.NotificationCenterManager` (pod `ExpoNotifications`, 57.0.26 and 58.1.12). The class has no `@objc(...)` rename in these versions. A short-name check such as `String(describing: type(of:))` drops the module and would match any class named `NotificationCenterManager`, so do not use it. Confirm the runtime names in the prototype on every supported build, including the prebuilt `EXNotifications.xcframework` variant of 0.32.17. Do not wrap delegates installed by other SDKs: some of them swizzle `setDelegate:` or replace delegate methods (Expo 58 warns about such libraries), and wrapping them could double-handle events. For those apps behavior stays as in 3.0.0. If Expo renames the class or module, the forwarder silently does not install and behavior is as in 3.0.0: no crash, but the original delegate conflict from section 1 returns. Document this coupling. Keep one strongly retained forwarder because the system stores its delegate weakly. Reuse it across registration calls. When `granted` is true, Reteno takes the slot in the authorization callback and the main-thread `userResponse` restores the existing forwarder if Reteno still owns the slot. During that brief interval, a notification callback may go directly to Reteno. When `granted` is false, Reteno leaves the delegate slot as it was and restoration is unnecessary. With no Expo delegate, leave Reteno's registration and startup behavior in place.
2. **Tap handling.** Deliver `didReceive` once to Reteno and once to `previous`. Use child callbacks for both delegates and invoke the system completion once after forwarding. Reteno completes synchronously. Expo can also complete through its subscribers and again from its manager.
3. **Foreground presentation.** Classify the push by a string `es_interaction_id`, matching Reteno's iOS parser. For a Reteno push, use Reteno's presentation options and call `previous` so Expo listeners receive the event. Discard Expo's presentation answer, which may arrive asynchronously. This preserves Reteno's default sound, badge and banner even when Expo has no JS handler. For a non-Reteno push, use the previous delegate's presentation options and discard Reteno's answer while retaining its existing receive callbacks. If the previous delegate lacks `willPresent`, use the system's no-presentation default. In either route, only the selected answer can reach the system, via a completion that runs once.
4. **Cycle protection.** Present the rules as a state → action table in the implementation so they are easy to review. Whether to extract the re-entry guard and the "system completion exactly once" wrapper into a small type with no UserNotifications/Expo dependencies was extracted into `ios/RetenoNotificationSupport.swift` (`OnceCompletion`, `ReentryGuard`) so it could be unit-tested once without a host app (open question 3). The tests were not kept in the repository; the forwarder logic itself is covered only by on-device runs with a debug counter. Confine access to the in-flight event set to the main queue. If a delegate callback arrives off main, dispatch the full handling to `DispatchQueue.main.async` before reading the set or forwarding. Run callbacks that arrive on main inline so synchronous re-entry sees the active key. Key the set by delegate method and `request.identifier`, including `actionIdentifier` for `didReceive`. Use a separate key for `openSettingsFor(nil)`. Insert the key before dispatching to the delegates and remove it with `defer` when the synchronous calls return. Expo 58 calls its chained delegate synchronously, so the guard only needs to cover that call stack. Route asynchronous presentation replies through the outer completion guard on main as well.
   - If the key is already in flight, skip further dispatch and Reteno tracking. For a nested `didReceive`, return without invoking the received completion. Expo 58 invokes that completion itself after its chained delegate returns. For a nested `willPresent`, answer its child callback with empty options so Expo can finish if it delegated its presentation decision back to us.
   - For a new entry, check `center.delegate !== self`. If true, another delegate owns the slot and has called the forwarder through its chain. Handle only the Reteno leg and skip `previous`. For an Expo 58 chained tap, pass Reteno a no-op completion. Reteno calls it synchronously, while Expo keeps and invokes its own tap completion. Passing Expo's handler to Reteno would add an extra completion call.
   - For chained `willPresent`, answer the callback supplied by Expo with Reteno's options for Reteno pushes and empty options for other pushes. Expo discards this answer if its own handler took responsibility and uses it as a fallback otherwise. Keep the re-entry guard after registration restores the forwarder, since Expo can still hold its reference to the forwarder.

`UserNotificationService` invokes `didReceiveNotificationUserInfo` for all pushes in both `willPresent` and `didReceive`. Reteno's JS received event can therefore also fire for non-Reteno pushes in the foreground or on a tap, and its JS clicked callback can fire on a tap. Preserve and test those callbacks. Native Reteno click tracking already checks that the payload parses as a Reteno notification.

### 4.3 Documentation

- Add a section about coexistence with `expo-notifications` to `docs/push-notifications.md`, `docs/android.md`, `docs/ios.md`.
- Document the platform-specific routing. iOS delivers Reteno foreground and tap events to Expo as well, while Reteno controls presentation when the forwarder owns the delegate slot. Android routes Reteno pushes exclusively through the Reteno service to avoid duplicate display.
- `docs/troubleshooting.md`: symptoms "taps on customer pushes do not arrive" and "push disappears in the foreground on Android".
- Summarize the coexistence changes and verification status in the 3.1.0 release notes.

## 5. Execution plan

1. Implement on the existing `v3.1.0` branch, based on tag `v3.0.0`.
2. Prepare `TestApp` with `expo-notifications`, controls for verification, a configurable `setNotificationHandler` and listeners.
3. Prototype iOS forwarding on Expo 54, 57 and 58 using an `ExpoAppDelegateSubscriber` registered under `apple.appDelegateSubscribers`. Verify on device that its launch hook sees the autolinked Expo delegate. Prioritize cold-start delivery, presentation ownership, repeated registration and cycle protection when Expo 58 reinstalls its own delegate.
4. iOS: implement the launch subscriber, its module configuration entry, `RetenoNotificationForwarder` and the `registerForRemoteNotifications` changes (4.2). The subscriber path uses the generated AppDelegate's existing Expo lifecycle dispatch.
5. Android: `RetenoMessagingService` with delegation (4.1) and `consumer-rules.pro` (keep rules for the reflected class, constructor and methods, wired via `consumerProguardFiles`).
6. Build iOS and Android (`TestApp`) on Expo 54 and 58 at minimum, including an **Expo 54 Android release build with R8 enabled**. Run the iOS prototype on 57 as well.
   - The R8 check needs a **non-debuggable** release build: R8 does not obfuscate a debuggable build, so renaming would not happen and the keep rules would pass untested. `TestApp/app.config.js` makes release debuggable by default. Regenerate the native project with `RETENO_RELEASE_DEBUGGABLE=0 npx expo prebuild --clean` and keep `android.enableMinifyInReleaseBuilds=true`.
   - After the build, check `android/app/build/outputs/mapping/release/mapping.txt`: `expo.modules.notifications.service.delegates.FirebaseMessagingDelegate`, its `(Context)` constructor and `onMessageReceived`, `onNewToken`, `onDeletedMessages` must map to themselves.
   - The current `TestApp` uses Expo 58, where `expo-notifications` already keeps its classes. The check that matters is on Expo 54, which needs a separate Expo 54 app.
   - **Expo 54 with New Architecture is a required check.** Expo 54 enables the New Architecture by default (`newArchEnabled: true`); confirm that the generated project really runs with it (`newArchEnabled` in `app.json`, Hermes, no `RCT_NEW_ARCH_ENABLED=0` in the `Podfile`). Build iOS and Android in both modes (Reteno-only and Reteno + `expo-notifications`) and run the coexistence screen on that build, so that the launch subscriber, the forwarder, `ExpoNotificationsBridge` and the optional-module detection (`requireOptionalNativeModule`) are exercised under the New Architecture. The R8 release check above should use this same Expo 54 New Architecture app.
   - **Temporary Expo 54 app (deleted).** The Expo 54 checks used a throwaway app outside this repository (`reteno-expo54-temp`: Expo `~54.0.36`, React Native 0.81.5, `expo-notifications ~0.32.17`, `newArchEnabled: true`). It was deleted after the checks, including the R8 release build, and was never tracked by git. To reproduce: create an Expo 54 app, install the SDK from a tarball (`npm pack --ignore-scripts` of `expo-reteno-sdk`, which also checks the published file list), use the placeholder `TEST_ONLY_PLACEHOLDER` instead of a real Reteno access key and no Firebase files (builds and static behavior only, not push delivery), and set `RETENO_EXPO_NOTIFICATIONS=0` for Reteno-only mode. Delete it again afterwards; do not commit or publish it.
   - Expo 54 with the Legacy Architecture (`newArchEnabled: false`) is compatibility-only (see `docs/README.md`) and optional for this feature; Expo 55 and newer are New Architecture only. Note that the iOS Legacy build compiles React Native 0.81 dependencies from source and can fail on newer Xcode versions independently of this SDK.
   - After the 3.1.0 R8 check, remove the temporary `RETENO_RELEASE_DEBUGGABLE` override from `TestApp/app.config.js`, including the `RELEASE_DEBUGGABLE` constant and its conditional in `withReleaseBuildDebuggable`.
7. Run the required tests from section 6.1. Optional: run section 6.2 when a non-Reteno push source is available, or hand it to the customer.
8. Update the documentation, bump the version to 3.1.0 and prepare the release notes.
9. Separately: prepare a proposal for the iOS team about chaining in `UserNotificationService` (not a blocker).

## 6. Tests

On real devices (APNs development and production, Android). Event **reception** and **display** are verified separately.

### 6.1 Required: Reteno pushes and push-independent checks

The test environment can send only Reteno pushes. These scenarios need no other push source.

| Scenario | Expected |
|---|---|
| iOS: Reteno push, tap (background, terminated) | Click recorded in Reteno, link/in-app opens; Expo listener also receives it |
| iOS: cold-start tap on a Reteno push | Reteno records the click, `Reteno.getInitialNotification()` returns the payload, **and** the Expo listener/last response is populated |
| iOS: Reteno push in foreground, with and without an Expo JS handler | Reteno's presentation options win. Expo's received listener also fires |
| iOS: `didReceive` and `willPresent` with duplicate child completions (Reteno push) | Count exactly one invocation of the system completion per event. Verify that only the presentation owner's options are used, including a late Expo reply |
| iOS: repeated `registerForRemoteNotifications()` | Forwarding is restored with the same forwarder and previous delegate |
| iOS: authorization denied | The delegate slot stays as it was, with no restoration or replacement |
| iOS 58: Expo reinstalls its delegate, then Reteno registers again (Reteno push) | Forwarding terminates in both delegate ownership states. **Forwarder owns the slot:** exactly one system completion, exactly one Reteno click-tracking event and one delivery to Expo. **Expo owns the slot:** Expo's `EmitterModule` and its manager each call the system completion, so Expo alone produces at least two calls (existing Expo behavior). Verify that the forwarder adds no completion call (Reteno gets a no-op completion and the handler supplied by Expo is not invoked), exactly one Reteno click-tracking event and one delivery to Expo. Test foreground replies with and without an active Expo handler, including when Expo relies on the chained reply. The forwarder's presentation policy resumes when it is restored |
| iOS: token in Reteno | Present (via plugin `AppDelegate`) |
| iOS: app without `expo-notifications`, including a relaunch after APNs registration | No forwarder is installed. Reteno's native callbacks and presentation continue to work |
| iOS: non-Expo third-party delegate installed before the subscriber's launch hook | The forwarder is **not** installed; behavior is as in 3.0.0 |
| Android: Reteno push | Shown by the SDK, delivery recorded, Expo does not duplicate it |
| Android: FCM token rotation (`onNewToken`) | Token reaches Reteno **and** `addPushTokenListener`; `getDevicePushTokenAsync()` returns the current token |
| Android: Expo 54 non-debuggable release build with R8 enabled (see section 5, step 6) | `mapping.txt` keeps the reflected class and members unrenamed. Reflection resolves the Expo delegate and all three methods. Exercise a Reteno push, token rotation and the dropped-messages callback |
| Expo 54 with New Architecture: iOS and Android, Reteno-only and coexistence builds (see section 5, step 6) | Both platforms build and launch. In coexistence mode the forwarder is installed at launch, a Reteno push tap reaches Reteno and the Expo listener, and Android token rotation reaches Reteno and `addPushTokenListener`. In Reteno-only mode no `expo-notifications` native code is present and nothing fails |
| Android: reflected Expo constructor or `onNewToken` throws | The error stays in the optional Expo path. Reteno has already processed the token |
| Android: app without `expo-notifications` | Unchanged, no reflection errors |

Coverage gap: on Android, Reteno pushes never reach the Expo delegate (4.1), so in 6.1 only token rotation exercises the Android Expo path. The customer's main Android symptom (a service push disappears in the foreground) is verified only in 6.2. Until 6.2 runs, the Android message forwarding is checked by review and compilation only.

### 6.2 Optional: non-Reteno (service) pushes

Run when a non-Reteno push source is available, for example a test message from the Firebase console or the FCM HTTP v1 API on Android, or `xcrun simctl push` with an `.apns` payload on the iOS simulator (the simulator does not cover APNs delivery or cold start reliably, so treat it as a smoke test). Otherwise ask the customer to run these scenarios on their build.

| Scenario | Expected |
|---|---|
| iOS: tap on a service push (foreground, background) | `addNotificationResponseReceivedListener` fires |
| iOS: cold-start tap on a service push | After launch, read the last response with the synchronous `Notifications.getLastNotificationResponse()` in `expo-notifications` 58.x. Use `await Notifications.getLastNotificationResponseAsync()` only on older versions that lack the synchronous API. The async method is deprecated in 58.x. Separately, verify that the listener fires when subscribed early |
| iOS: service push in foreground | Shown according to the customer's `setNotificationHandler` |
| iOS: non-Reteno push in foreground or tapped | Expo receives the event. The existing Reteno JS received callback can fire, while Reteno click tracking ignores non-Reteno payloads |
| iOS 58: Expo reinstalls its delegate (service push) | Same completion expectations as the 6.1 iOS 58 row, without click tracking |
| iOS: Reteno-style payload with a non-string (numeric) `es_interaction_id` | Treated as a non-Reteno push by both the forwarder and Reteno's parser: no Reteno click tracking, Expo receives the event. With the forwarder in the slot, the system completion is called exactly once (for the Expo-owned slot, see the 6.1 iOS 58 row) |
| Android: `notification` push in foreground | Event reaches `expo-notifications` listener; display follows its handler |
| Android: data-only push | Event **received** (verify separately) and **displayed** only when the payload and handler policy say so |
| Android: non-Reteno push | `reteno-custom-push-received` still fires, **with and without** `expo-notifications` installed; with it, the Expo listener also receives the push |
| Android: reflected Expo `onMessageReceived` throws | `reteno-custom-push-received` still fires for the non-Reteno push |
| Android: Expo 54 release build with R8 enabled (service push) | The reflected `onMessageReceived` delivers the push to Expo |

Customer-priority scenarios: Android token rotation (6.1); Android foreground service push and iOS service-push taps from background and cold start (6.2); iOS Reteno taps from background and cold start (6.1). Because the customer's own reports concern service pushes, confirm 6.2 with the customer before closing the request.

Security/robustness tests: malformed or empty payload, missing Expo class (reflection must not throw), repeated registration calls, no leakage of tokens/PII in logs (do not log payloads or tokens).

## 7. Open questions

1. **Partly answered:** the customer uses **Expo 54**. Still to confirm: their exact `expo-notifications` version (we built against `~0.32.17`, pod `EXNotifications`, which is in the forwarder allow-list) and that the generated build uses the `notificationService: "apns"` plugin configuration for their APNs setup. Expo 54 is therefore the primary target for the section 6 device checks; use `getLastNotificationResponseAsync()` there, since the synchronous API is the 58.x one.
2. **Resolved:** `expo-notifications` is **not** declared as a peer dependency (not even an optional one). The SDK does not import it (Android uses reflection, iOS detects Expo's delegate by class name) and the application owns its own modules, so the SDK takes no responsibility for their presence or version. Apps without `expo-notifications` install and behave as before.
3. **Resolved:** the unit tests were run once and removed (no `test_spec` kept). Original question: add a `test_spec` to the podspec so the dependency-free re-entry guard and exactly-once completion type (4.2, item 4) get unit tests, or accept on-device verification only? If a `test_spec` is added, note that the podspec's `s.source_files = "**/*.{h,m,mm,swift,hpp,cpp}"` recursively picks up every source file under `ios/`. Keep the tests outside `ios/` or add `s.exclude_files` for the test directory. Otherwise XCTest files are compiled into the main target and break the build.

## 8. Risks

1. Android reflection depends on Expo implementation classes whose names or signatures may change. Check class availability, preserve the Reteno path if forwarding is unavailable and verify the consumer rules in a minified Expo 54 release.
2. Additional FCM services with the same priority, for example a configuration with `@react-native-firebase/messaging`, can compete with Reteno for `MESSAGING_EVENT`. Inspect the merged manifest and verify the selected service if the integration includes another FCM provider.
3. iOS cold-start delivery depends on installing the forwarder before launch finishes. Validate both service and Reteno taps on device. Expo 58 can subsequently reinstall itself, so test re-entry protection and restoration of the forwarder.
4. Duplicate completions or an asynchronous reply from the non-authoritative delegate can break tap handling or foreground presentation. Verify callback counts and presentation ownership for both push types.
5. Expo 54 runs on the New Architecture by default, and its React Native 0.81 toolchain differs from Expo 58. Launch-time subscriber dispatch, the optional-module detection and the build setup could behave differently there. Cover it with the required Expo 54 New Architecture check (section 5, step 6).

## 9. Versioning

**3.1.0.** New backward-compatible behavior touching the FCM service and the notification delegate. On iOS, apps without Expo's notification delegate retain the current Reteno behavior. On Android, the existing Reteno path also runs when `expo-notifications` is absent. Both platform changes ship together.

## 10. Existing behavior outside this change

With the APNs plugin callback and Reteno's `.automatic` token mode, calling `registerForRemoteNotifications()` enables Reteno's swizzler. The swizzled callback processes the token and then calls the original AppDelegate callback, which also processes it. This can schedule two device upserts for the same APNs registration. Keep token deduplication outside this change.
