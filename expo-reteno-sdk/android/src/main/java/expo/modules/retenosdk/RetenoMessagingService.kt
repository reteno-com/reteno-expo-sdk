package expo.modules.retenosdk

import com.google.firebase.messaging.RemoteMessage
import com.reteno.fcm.RetenoFirebaseMessagingService

/**
 * FCM service for Reteno. Android delivers `MESSAGING_EVENT` to a single service, and this one takes
 * precedence over the service of `expo-notifications`. Reteno always processes the event first
 * (including the `reteno-custom-push-received` event for non-Reteno pushes); the optional
 * `expo-notifications` delegate is notified afterwards so its listeners keep working.
 */
class RetenoMessagingService : RetenoFirebaseMessagingService() {

  override fun onNewToken(token: String) {
    super.onNewToken(token)
    ExpoNotificationsBridge.onNewToken(applicationContext, token)
  }

  override fun onMessageReceived(message: RemoteMessage) {
    super.onMessageReceived(message)
    if (!isReteno(message)) {
      ExpoNotificationsBridge.onMessageReceived(applicationContext, message)
    }
  }

  override fun onDeletedMessages() {
    super.onDeletedMessages()
    ExpoNotificationsBridge.onDeletedMessages(applicationContext)
  }

  private fun isReteno(message: RemoteMessage): Boolean =
    message.data.containsKey(KEY_ES_INTERACTION_ID)

  private companion object {
    const val KEY_ES_INTERACTION_ID = "es_interaction_id"
  }
}
