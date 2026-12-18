import ExpoModulesCore
import Foundation
import Reteno
import UserNotifications

/// Runs `block` once. Safe to call from any thread; later calls are ignored.
final class OnceCompletion<Value> {
	private let lock = NSLock()
	private var handler: ((Value) -> Void)?

	init(_ handler: @escaping (Value) -> Void) {
		self.handler = handler
	}

	func call(_ value: Value) {
		lock.lock()
		let pending = handler
		handler = nil
		lock.unlock()
		pending?(value)
	}
}

/// Keeps `expo-notifications` working next to Reteno.
///
/// `UNUserNotificationCenter` has a single delegate, and Reteno takes it in `registerForRemoteNotifications`.
/// When `expo-notifications` owns the delegate at launch, this forwarder takes the slot and passes events
/// to both Reteno and Expo's `NotificationCenterManager`. Delegates installed by other SDKs are left alone.
final class RetenoNotificationForwarder: NSObject, UNUserNotificationCenterDelegate {
	static let shared = RetenoNotificationForwarder()

	/// Fully qualified runtime names of Expo's delegate (pod `EXNotifications` in expo-notifications 0.32.x,
	/// `ExpoNotifications` in 57+). A short-name check would match any class with the same name.
	private static let expoDelegateClassNames: Set<String> = [
		"EXNotifications.NotificationCenterManager",
		"ExpoNotifications.NotificationCenterManager"
	]
	private static let retenoInteractionIdKey = "es_interaction_id"

	/// Expo's delegate. Retained strongly: the notification center keeps its delegate weakly.
	private var previous: UNUserNotificationCenterDelegate?
	/// Events being handled on the main queue; guards against re-entry through Expo's chained delegate.
	private var inFlight = Set<String>()

	private override init() {
		super.init()
	}

	private var reteno: UNUserNotificationCenterDelegate { Reteno.userNotificationService }

	// MARK: Installation

	/// Called at launch. Wraps Expo's delegate only; otherwise does nothing.
	func installIfNeeded() {
		runOnMain {
			let center = UNUserNotificationCenter.current()
			guard let current = center.delegate, current !== self else { return }
			guard Self.expoDelegateClassNames.contains(NSStringFromClass(type(of: current))) else { return }
			self.previous = current
			center.delegate = self
		}
	}

	/// Called after `registerForRemoteNotifications`, when Reteno may have replaced the forwarder.
	func restoreIfNeeded() {
		runOnMain {
			guard self.previous != nil else { return }
			let center = UNUserNotificationCenter.current()
			guard let current = center.delegate, current !== self else { return }
			// Only take the slot back from Reteno; any other owner (for example Expo 58 chaining us) keeps it.
			guard current === (Reteno.userNotificationService as AnyObject) else { return }
			center.delegate = self
		}
	}

	private func runOnMain(_ block: @escaping () -> Void) {
		if Thread.isMainThread {
			block()
		} else {
			DispatchQueue.main.async(execute: block)
		}
	}

	// MARK: UNUserNotificationCenterDelegate

	func userNotificationCenter(
		_ center: UNUserNotificationCenter,
		willPresent notification: UNNotification,
		withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
	) {
		let system = OnceCompletion(completionHandler)
		runOnMain {
			let key = "willPresent|" + notification.request.identifier
			guard !self.inFlight.contains(key) else {
				system.call([])
				return
			}
			self.inFlight.insert(key)
			defer { self.inFlight.remove(key) }

			let isReteno = Self.isRetenoPush(notification.request.content.userInfo)
			// Another delegate (Expo 58) owns the slot and chained us: answer only for the Reteno leg.
			let chained = center.delegate !== self

			if chained {
				if isReteno {
					self.reteno.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: { system.call($0) })
				} else {
					self.reteno.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: { _ in })
					system.call([])
				}
				return
			}

			if isReteno {
				// Expo listeners get the event; Reteno decides how the push is presented.
				self.previous?.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: { _ in })
				let answered: Void? = self.reteno.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: { system.call($0) })
				if answered == nil { system.call([]) }
			} else {
				// Keep Reteno's receive callbacks; the previous delegate decides how the push is presented.
				self.reteno.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: { _ in })
				let answered: Void? = self.previous?.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: { system.call($0) })
				if answered == nil { system.call([]) }
			}
		}
	}

	func userNotificationCenter(
		_ center: UNUserNotificationCenter,
		didReceive response: UNNotificationResponse,
		withCompletionHandler completionHandler: @escaping () -> Void
	) {
		let system = OnceCompletion<Void>({ completionHandler() })
		runOnMain {
			let key = "didReceive|" + response.notification.request.identifier + "|" + response.actionIdentifier
			// Nested call: the delegate that chained us completes the system handler itself.
			guard !self.inFlight.contains(key) else { return }
			self.inFlight.insert(key)
			defer { self.inFlight.remove(key) }

			let chained = center.delegate !== self
			self.reteno.userNotificationCenter?(center, didReceive: response, withCompletionHandler: {})
			if chained {
				// Expo keeps and calls its own completion; do not touch the one it passed.
				return
			}
			self.previous?.userNotificationCenter?(center, didReceive: response, withCompletionHandler: {})
			system.call(())
		}
	}

	func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
		runOnMain {
			let key = "openSettingsFor"
			guard !self.inFlight.contains(key) else { return }
			self.inFlight.insert(key)
			defer { self.inFlight.remove(key) }
			guard center.delegate === self else { return }
			self.previous?.userNotificationCenter?(center, openSettingsFor: notification)
		}
	}

	// MARK: Helpers

	/// Matches Reteno's iOS parser, which requires a string value.
	private static func isRetenoPush(_ userInfo: [AnyHashable: Any]) -> Bool {
		userInfo[retenoInteractionIdKey] is String
	}
}

/// Installs the forwarder during launch, after Expo's own subscribers have been created.
public class RetenoNotificationsAppDelegateSubscriber: ExpoAppDelegateSubscriber {
	public func application(
		_ application: UIApplication,
		didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
	) -> Bool {
		RetenoNotificationForwarder.shared.installIfNeeded()
		return false
	}
}
