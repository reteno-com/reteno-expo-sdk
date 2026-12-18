// Verification helper for the expo-reteno-sdk / expo-notifications coexistence scenarios
// (see EXPO_NOTIFICATIONS_COEXISTENCE_WORKFLOW.md, section 6).
// Register listeners at app start when the native module is present to observe cold-start taps.
import { requireOptionalNativeModule } from "expo";
import type { NotificationRequest } from "expo-notifications";
import { Platform } from "react-native";

const Notifications = requireOptionalNativeModule("ExpoNotificationsEmitter")
  ? (require("expo-notifications") as typeof import("expo-notifications"))
  : null;

export const hasExpoNotifications = Notifications !== null;

export type ExpoNotificationEvent = {
  time: string;
  kind: string;
  detail: string;
};

let events: ExpoNotificationEvent[] = [];
const listeners = new Set<() => void>();

let showInForeground = true;

const emit = () => listeners.forEach((listener) => listener());

export const addExpoNotificationEvent = (kind: string, detail: unknown) => {
  const text =
    typeof detail === "string" ? detail : JSON.stringify(detail ?? null);
  events = [
    { time: new Date().toISOString().slice(11, 23), kind, detail: text },
    ...events,
  ].slice(0, 30);
  emit();
};

export const getExpoNotificationEventsSnapshot = () => events;

export const subscribeToExpoNotificationEvents = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};

export const clearExpoNotificationEvents = () => {
  events = [];
  emit();
};

export const getShowInForeground = () => showInForeground;
export const setShowInForeground = (value: boolean) => {
  showInForeground = value;
  addExpoNotificationEvent("handler", `showInForeground=${value}`);
};

const summarize = (request: NotificationRequest) => ({
  id: request.identifier,
  title: request.content.title,
  data: request.content.data,
});

if (Notifications) {
  Notifications.setNotificationHandler({
    handleNotification: async (notification) => {
      addExpoNotificationEvent("handleNotification", summarize(notification.request));
      return {
        shouldPlaySound: false,
        shouldSetBadge: false,
        shouldShowBanner: showInForeground,
        shouldShowList: showInForeground,
      };
    },
  });

  Notifications.addNotificationReceivedListener((notification) => {
    addExpoNotificationEvent("received", summarize(notification.request));
  });

  Notifications.addNotificationResponseReceivedListener((response) => {
    addExpoNotificationEvent("response (tap)", {
      ...summarize(response.notification.request),
      action: response.actionIdentifier,
    });
  });

  Notifications.addPushTokenListener((token) => {
    // On Android, FCM token rotation must reach expo-notifications.
    addExpoNotificationEvent("pushToken", {
      type: token.type,
      length: String(token.data).length,
    });
  });

  const lastResponse = Notifications.getLastNotificationResponse();
  if (lastResponse) {
    addExpoNotificationEvent("lastResponse (cold start)", {
      ...summarize(lastResponse.notification.request),
      action: lastResponse.actionIdentifier,
    });
  }
}

export const requestExpoNotificationPermission = async () => {
  if (!Notifications) return;
  const { status } = await Notifications.requestPermissionsAsync();
  addExpoNotificationEvent("permission", status);
  return status;
};

export const getDevicePushToken = async () => {
  if (!Notifications) return;
  const token = await Notifications.getDevicePushTokenAsync();
  addExpoNotificationEvent("devicePushToken", {
    platform: Platform.OS,
    type: token.type,
    length: String(token.data).length,
  });
};
