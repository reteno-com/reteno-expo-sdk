package expo.modules.retenosdk

import android.content.Context
import android.util.Log
import com.google.firebase.messaging.RemoteMessage
import java.lang.reflect.Method

/**
 * Forwards FCM callbacks to `expo-notifications` when it is installed, without a build-time dependency.
 *
 * It reflects on `expo.modules.notifications.service.delegates.FirebaseMessagingDelegate`
 * (constructor `(Context)`, `onMessageReceived`, `onNewToken`, `onDeletedMessages`). Every failure
 * stays inside this optional path: Reteno has already processed the callback when this runs.
 * Diagnostics never include message payloads or tokens.
 * Keep rules for the reflected members are in `consumer-rules.pro`.
 */
internal object ExpoNotificationsBridge {
  private const val TAG = "ExpoRetenoSdk"
  private const val DELEGATE_CLASS =
    "expo.modules.notifications.service.delegates.FirebaseMessagingDelegate"

  private class Target(
    val delegate: Any,
    val onMessageReceived: Method,
    val onNewToken: Method,
    val onDeletedMessages: Method
  )

  private val lock = Any()
  private var target: Target? = null
  private var resolved = false

  fun onMessageReceived(context: Context, message: RemoteMessage) {
    invoke(context) { it.onMessageReceived.invoke(it.delegate, message) }
  }

  fun onNewToken(context: Context, token: String) {
    invoke(context) { it.onNewToken.invoke(it.delegate, token) }
  }

  fun onDeletedMessages(context: Context) {
    invoke(context) { it.onDeletedMessages.invoke(it.delegate) }
  }

  private fun invoke(context: Context, call: (Target) -> Unit) {
    try {
      val resolvedTarget = resolve(context) ?: return
      call(resolvedTarget)
    } catch (t: Throwable) {
      Log.w(TAG, "Forwarding to expo-notifications failed: ${t.javaClass.simpleName}")
    }
  }

  private fun resolve(context: Context): Target? {
    synchronized(lock) {
      if (resolved) return target
      resolved = true
      target = try {
        val clazz = Class.forName(DELEGATE_CLASS)
        val delegate = clazz.getConstructor(Context::class.java).newInstance(context.applicationContext)
        Target(
          delegate = delegate,
          onMessageReceived = clazz.getMethod("onMessageReceived", RemoteMessage::class.java),
          onNewToken = clazz.getMethod("onNewToken", String::class.java),
          onDeletedMessages = clazz.getMethod("onDeletedMessages")
        )
      } catch (e: ClassNotFoundException) {
        null // expo-notifications is not installed
      } catch (t: Throwable) {
        Log.w(TAG, "expo-notifications delegate is unavailable: ${t.javaClass.simpleName}")
        null
      }
      return target
    }
  }
}
