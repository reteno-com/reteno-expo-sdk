# Members of expo-notifications reflected by ExpoNotificationsBridge. Needed for minified builds of
# Expo 54 (expo-notifications 0.32.x does not wire its own consumer rules); redundant on newer versions.
-keep class expo.modules.notifications.service.delegates.FirebaseMessagingDelegate {
    public <init>(android.content.Context);
    public void onMessageReceived(com.google.firebase.messaging.RemoteMessage);
    public void onNewToken(java.lang.String);
    public void onDeletedMessages();
}
