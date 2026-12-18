"use strict";

// Checks the pieces of the `expo-notifications` coexistence feature (3.1.0) that live in the native
// module, not in the config plugin: the iOS launch subscriber, the Android consumer ProGuard rules
// and what is published to npm. They guard against a silent regression such as a file missing
// from the npm package.

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..", "..");
const read = (...p) => fs.readFileSync(path.join(root, ...p), "utf8");
const exists = (...p) => fs.existsSync(path.join(root, ...p));

test("iOS launch subscriber is registered and implemented", () => {
  const config = JSON.parse(read("expo-module.config.json"));
  const subscribers = config.apple.appDelegateSubscribers;
  assert.deepEqual(subscribers, ["RetenoNotificationsAppDelegateSubscriber"]);

  const source = read("ios", "RetenoNotificationForwarder.swift");
  assert.match(
    source,
    /class RetenoNotificationsAppDelegateSubscriber: ExpoAppDelegateSubscriber/
  );
  // The forwarder must only wrap Expo's delegate, identified by its fully qualified runtime name.
  assert.match(source, /"EXNotifications\.NotificationCenterManager"/);
  assert.match(source, /"ExpoNotifications\.NotificationCenterManager"/);
  assert.match(source, /NSStringFromClass\(type\(of: current\)\)/);
});

test("registerForRemoteNotifications restores the forwarder after Reteno takes the delegate", () => {
  const module = read("ios", "ExpoRetenoSdkModule.swift");
  assert.match(module, /RetenoNotificationForwarder\.shared\.restoreIfNeeded\(\)/);
});

test("Android consumer ProGuard rules are shipped and wired", () => {
  assert.ok(exists("android", "consumer-rules.pro"));
  const gradle = read("android", "build.gradle");
  assert.match(gradle, /consumerProguardFiles 'consumer-rules\.pro'/);

  const rules = read("android", "consumer-rules.pro");
  for (const member of [
    "expo.modules.notifications.service.delegates.FirebaseMessagingDelegate",
    "<init>(android.content.Context)",
    "onMessageReceived(com.google.firebase.messaging.RemoteMessage)",
    "onNewToken(java.lang.String)",
    "onDeletedMessages()",
  ]) {
    assert.ok(rules.includes(member), `consumer-rules.pro misses ${member}`);
  }

  const files = JSON.parse(read("package.json")).files;
  assert.ok(
    files.includes("android/consumer-rules.pro"),
    "android/consumer-rules.pro is not in the npm `files`"
  );
});

test("Android bridge reflects exactly the members kept by the ProGuard rules", () => {
  const bridge = read(
    "android",
    "src",
    "main",
    "java",
    "expo",
    "modules",
    "retenosdk",
    "ExpoNotificationsBridge.kt"
  );
  assert.ok(
    bridge.includes(
      "expo.modules.notifications.service.delegates.FirebaseMessagingDelegate"
    )
  );
  for (const method of ["onMessageReceived", "onNewToken", "onDeletedMessages"]) {
    assert.ok(bridge.includes(`"${method}"`), `bridge does not reflect ${method}`);
  }
});

test("every fixture AppDelegate dispatches Expo subscribers", () => {
  // The launch subscriber is called from ExpoAppDelegate.application(_:didFinishLaunchingWithOptions:).
  const fixtures = path.join(root, "plugin", "__fixtures__");
  const variants = fs
    .readdirSync(fixtures)
    .filter((name) => name.startsWith("sdk-"));
  assert.ok(variants.length > 0);

  for (const variant of variants) {
    const delegate = findFile(path.join(fixtures, variant), "AppDelegate.swift");
    assert.ok(delegate, `${variant}: AppDelegate.swift not found`);
    const source = fs.readFileSync(delegate, "utf8");
    assert.match(source, /ExpoAppDelegate/, `${variant}: not an ExpoAppDelegate`);
    assert.match(
      source,
      /return super\.application\(application, didFinishLaunchingWithOptions: launchOptions\)/,
      `${variant}: does not call super.application(didFinishLaunching...)`
    );
  }
});

function findFile(dir, name) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      const found = findFile(full, name);
      if (found) return found;
    } else if (entry.name === name) {
      return full;
    }
  }
  return null;
}
