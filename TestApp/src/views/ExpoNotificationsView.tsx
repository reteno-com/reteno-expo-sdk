import { useSyncExternalStore, useState } from "react";
import { ScrollView, Text } from "react-native";
import { Block, Button, ScreenContainer } from "src/components";
import {
  clearExpoNotificationEvents,
  getDevicePushToken,
  getExpoNotificationEventsSnapshot,
  getShowInForeground,
  requestExpoNotificationPermission,
  setShowInForeground,
  subscribeToExpoNotificationEvents,
} from "src/expoNotificationsStore";

export const ExpoNotificationsView = () => {
  const events = useSyncExternalStore(
    subscribeToExpoNotificationEvents,
    getExpoNotificationEventsSnapshot,
    getExpoNotificationEventsSnapshot,
  );
  const [showInForeground, setShow] = useState(getShowInForeground());

  const toggleForeground = () => {
    const next = !showInForeground;
    setShowInForeground(next);
    setShow(next);
  };

  return (
    <ScreenContainer>
      <ScrollView contentContainerStyle={{ gap: 8 }}>
        <Block title="expo-notifications (customer's own pushes)">
          <Text>
            Events below come from expo-notifications listeners. Send a push
            without es_interaction_id to simulate a service push, and a Reteno
            push to check both paths.
          </Text>
          <Button
            text="Request permission (expo-notifications)"
            onPress={requestExpoNotificationPermission}
          />
          <Button text="Get device push token" onPress={getDevicePushToken} />
          <Button
            text={`Foreground presentation: ${showInForeground ? "ON" : "OFF"}`}
            onPress={toggleForeground}
          />
          <Button text="Clear" onPress={clearExpoNotificationEvents} />
        </Block>
        <Block title="Events (newest first)">
          {events.length ? (
            events.map((event, index) => (
              <Text key={`${event.time}-${index}`}>
                {event.time} {event.kind}: {event.detail}
              </Text>
            ))
          ) : (
            <Text>No events yet</Text>
          )}
        </Block>
      </ScrollView>
    </ScreenContainer>
  );
};
