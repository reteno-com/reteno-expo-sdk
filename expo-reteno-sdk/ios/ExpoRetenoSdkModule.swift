import ExpoModulesCore
import Reteno
import Foundation

enum InAppSource {
	case displayRules
	case pushNotification
	
	var value: String {
		switch self {
		case .displayRules:
			return "DISPLAY_RULES"
		case .pushNotification:
			return "PUSH_NOTIFICATION"
		}
	}
}

struct InAppDataPayload {
	let id: String? = ""
	let source: InAppSource? = .displayRules
}

enum RetenoExpoEvent {
	case onPushNotificationReceived
	case onPushNotificationClicked
	case onPushButtonClicked
	case inAppCustomDataReceived
	case beforeInAppDisplay
	case onInAppDisplay
	case beforeInAppClose
	case afterInAppClose
	case onInAppError
	case unreadMessagesCount

	var value: String {
		switch self {
			/// Push Notifications
			case .onPushNotificationReceived :
				return "reteno-push-received"
			case .onPushNotificationClicked :
				return "reteno-push-clicked"
			case .onPushButtonClicked :
				return "reteno-push-button-clicked"
			/// Link handler
			case .inAppCustomDataReceived:
				return "reteno-in-app-custom-data-received"
			/// In-App Events
			case .beforeInAppDisplay:
				return "reteno-before-in-app-display"
			case .onInAppDisplay:
				return "reteno-on-in-app-display"
			case .beforeInAppClose:
				return "reteno-before-in-app-close"
			case .afterInAppClose:
				return "reteno-after-in-app-close"
			case .onInAppError:
				return "reteno-on-in-app-error"
			/// App Inbox
			case .unreadMessagesCount:
				return "reteno-unread-messages-count"
		}
	}
}

public class ExpoRetenoSdkModule: Module {
	// Each module class must implement the definition function. The definition consists of components
	// that describes the module's functionality and behavior.
	// See https://docs.expo.dev/modules/module-api for more details about available components.
	private static let autoOpenLinksKey = "RetenoAutoOpenLinks"
	private static let pendingInitialNotificationLock = NSLock()
	private static var pendingInitialNotification: [String: Any]?
	private static var sdkInitialized = false
	private static var delayedStartCalled = false
	private static var fcmBridgeInstalled = false
	private static var fcmTokenObserver: NSObjectProtocol?
	private let pushClickListenerLock = NSLock()
	private var _hasPushClickListener = false

	private var hasPushClickListener: Bool {
		get {
			pushClickListenerLock.lock()
			defer { pushClickListenerLock.unlock() }
			return _hasPushClickListener
		}
		set {
			pushClickListenerLock.lock()
			_hasPushClickListener = newValue
			pushClickListenerLock.unlock()
		}
	}
	
	private static var autoOpenLinks: Bool {
			get {
					if UserDefaults.standard.object(forKey: autoOpenLinksKey) == nil {
							return true // default value
					}
					return UserDefaults.standard.bool(forKey: autoOpenLinksKey)
			}
			set {
					UserDefaults.standard.set(newValue, forKey: autoOpenLinksKey)
			}
	}

	/// Keeps a notification response received during native startup until JavaScript asks for it.
	/// This is intentionally process-local so an unconsumed notification cannot leak into a later launch.
	public static func storePendingInitialNotification(_ userInfo: [AnyHashable: Any]) {
		let normalized = normalizeUserInfo(userInfo)
		guard !normalized.isEmpty else { return }

		pendingInitialNotificationLock.lock()
		pendingInitialNotification = normalized
		pendingInitialNotificationLock.unlock()
	}

	private static func consumePendingInitialNotification() -> [String: Any]? {
		pendingInitialNotificationLock.lock()
		defer { pendingInitialNotificationLock.unlock() }

		let notification = pendingInitialNotification
		pendingInitialNotification = nil
		return notification
	}

	private static func normalizeUserInfo(_ userInfo: [AnyHashable: Any]) -> [String: Any] {
		Dictionary(uniqueKeysWithValues: userInfo.compactMap { key, value in
			guard let stringKey = key as? String else { return nil }
			return (stringKey, value)
		})
	}

	@objc public static func delayedStart() {
		guard !sdkInitialized, !delayedStartCalled else { return }
		Reteno.delayedStart()
		delayedStartCalled = true
	}
	
	public func definition() -> ModuleDefinition {
		// Sets the name of the module that JavaScript code will use to refer to the module. Takes a string as an argument.
		// Can be inferred from module's class name, but it's recommended to set it explicitly for clarity.
		// The module will be accessible from `requireNativeModule('ExpoSdk')` in JavaScript.
		
		Name("ExpoRetenoSdk")
		
		Events(
			RetenoExpoEvent.onPushNotificationReceived.value,
			RetenoExpoEvent.onPushNotificationClicked.value,
			RetenoExpoEvent.onPushButtonClicked.value,
			RetenoExpoEvent.inAppCustomDataReceived.value,
			RetenoExpoEvent.beforeInAppDisplay.value,
			RetenoExpoEvent.onInAppDisplay.value,
			RetenoExpoEvent.beforeInAppClose.value,
			RetenoExpoEvent.afterInAppClose.value,
			RetenoExpoEvent.onInAppError.value,
			RetenoExpoEvent.unreadMessagesCount.value
		)

		OnStartObserving(RetenoExpoEvent.onPushNotificationClicked.value) {
			self.hasPushClickListener = true
		}

		OnStopObserving(RetenoExpoEvent.onPushNotificationClicked.value) {
			self.hasPushClickListener = false
		}
		
		OnCreate {
			let module = self
			DispatchQueue.main.async {
				// Legacy AppDelegate integration path: some host apps manually post RetenoLinkReceived
				// via NotificationCenter from their own Reteno.addLinkHandler.
				NotificationCenter.default.addObserver(
					module,
					selector: #selector(ExpoRetenoSdkModule.handleLinkReceived(_:)),
					name: NSNotification.Name("RetenoLinkReceived"),
					object: nil
				)

				// Reteno keeps callback closures on static services. Rebind them whenever Expo
				// creates a new module instance, such as after a JavaScript reload.
				if ExpoRetenoSdkModule.sdkInitialized {
					module.setupRetenoCallbacks()
				} else if let apiKey = Bundle.main.infoDictionary?["RetenoSDKKey"] as? String,
				          !apiKey.isEmpty {
					// Config-plugin auto-init: initialize the SDK now so JavaScript never needs
					// to call Reteno.initialize() explicitly.
					let isDebugMode = Bundle.main.infoDictionary?["RetenoIsDebugMode"] as? Bool ?? false
					let configuration = RetenoConfiguration(
						isAutomaticScreenReportingEnabled: false,
						isAutomaticAppLifecycleReportingEnabled: true,
						isApplicationForegroundLifecycleReportingEnabled: false,
						isAutomaticPushSubscriptionReportingEnabled: true,
						sessionConfiguration: RetenoSessionConfiguration(
							sessionDuration: RetenoSessionConfiguration.default.sessionDuration,
							isSessionStartReportingEnabled: true,
							isSessionEndReportingEnabled: false
						),
						isPausedInAppMessages: false,
						inAppMessagesPauseBehaviour: .postponeInApps,
						isDebugMode: isDebugMode
					)
					if ExpoRetenoSdkModule.delayedStartCalled {
						Reteno.delayedSetup(apiKey: apiKey, deviceTokenHandlingMode: .automatic, configuration: configuration)
					} else {
						Reteno.start(apiKey: apiKey, deviceTokenHandlingMode: .automatic, configuration: configuration)
					}
					module.setupRetenoCallbacks()
					ExpoRetenoSdkModule.sdkInitialized = true
				}
			}
		}

		// OnDestroy {
			//			print("OnDestroy")
			//			NotificationCenter.default.removeObserver(
			//				self,
			//				name: .pushReceived,
			//				object: nil
			//			)
		// }

		// Android flushes link events queued before JavaScript subscribes.
		// iOS delivers them through Reteno.addLinkHandler directly.
		Function("startListeningForInAppCustomData") {}

		AsyncFunction("initialize") { (payload: [String: Any], promise: Promise) -> Void in
			if ExpoRetenoSdkModule.sdkInitialized {
				setupRetenoCallbacks()
				promise.resolve(true)
				return
			}

			guard let apiKey = (payload["apiKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
						!apiKey.isEmpty else {
				promise.reject("100", "Missing argument: apiKey")
				return
			}

			let lifecycleOptionsInput = payload["lifecycleTrackingOptions"]
			let lifecycleOptions = ExpoRetenoSdkModule.parseLifecycleTrackingOptions(lifecycleOptionsInput)
			if lifecycleOptionsInput != nil && lifecycleOptions == nil {
				promise.reject(
					"100",
					"Invalid argument: lifecycleTrackingOptions. Expected 'ALL', 'NONE', or lifecycle options object."
				)
				return
			}

			let sessionDurationSeconds: TimeInterval = {
				if let seconds = payload["sessionDurationSeconds"] as? Double, seconds > 0 {
					return seconds
				}
				if let seconds = payload["sessionDurationSeconds"] as? Int, seconds > 0 {
					return Double(seconds)
				}
				return RetenoSessionConfiguration.default.sessionDuration
			}()

			let deviceTokenMode: DeviceTokenHandlingMode = {
				let raw = (payload["iosDeviceTokenHandlingMode"] as? String)?.lowercased()
				return raw == "manual" ? .manual : .automatic
			}()

			let configuration = RetenoConfiguration(
				isAutomaticScreenReportingEnabled: false,
				isAutomaticAppLifecycleReportingEnabled: lifecycleOptions?.appLifecycleEnabled ?? true,
				isApplicationForegroundLifecycleReportingEnabled: lifecycleOptions?.foregroundLifecycleEnabled ?? false,
				isAutomaticPushSubscriptionReportingEnabled: lifecycleOptions?.pushSubscriptionEnabled ?? true,
				sessionConfiguration: RetenoSessionConfiguration(
					sessionDuration: sessionDurationSeconds,
					isSessionStartReportingEnabled: lifecycleOptions?.sessionStartEventsEnabled ?? true,
					isSessionEndReportingEnabled: lifecycleOptions?.sessionEndEventsEnabled ?? false
				),
				isPausedInAppMessages: (payload["pauseInAppMessages"] as? Bool) ?? false,
				inAppMessagesPauseBehaviour: .postponeInApps,
				isDebugMode: (payload["isDebugMode"] as? Bool) ?? false
			)

			if ExpoRetenoSdkModule.delayedStartCalled {
				Reteno.delayedSetup(apiKey: apiKey, deviceTokenHandlingMode: deviceTokenMode, configuration: configuration)
			} else {
				Reteno.start(apiKey: apiKey, deviceTokenHandlingMode: deviceTokenMode, configuration: configuration)
			}

			setupRetenoCallbacks()

			if deviceTokenMode == .manual {
				ExpoRetenoSdkModule.installFCMBridgeIfAvailable()
			}

			ExpoRetenoSdkModule.sdkInitialized = true
			promise.resolve(true)
		}.runOnQueue(.main)

    // Push notifications
		AsyncFunction("setDeviceToken") { (deviceToken: String, promise: Promise) -> Void in
			Reteno.userNotificationService.processRemoteNotificationsToken(deviceToken)
			promise.resolve(true)
		}
		
		AsyncFunction("registerForRemoteNotifications") { () -> Void in
			Reteno.userNotificationService.registerForRemoteNotifications(
				with: [.sound, .alert, .badge],
				userResponse: { _ in
					// Reteno has just taken the notification center delegate; give Expo's delegate its events back.
					RetenoNotificationForwarder.shared.restoreIfNeeded()
				}
			)
		}
		
		AsyncFunction("getInitialNotification") { (promise: Promise) -> Void in
			if let pending = ExpoRetenoSdkModule.consumePendingInitialNotification() {
				// The SDK may expose the same response as its cold-start response. Clear it so
				// getInitialNotification remains a consume-once API.
				Reteno.userNotificationService.coldStartNotificationResponse = nil
				promise.resolve(pending)
				return
			}

			if let response = Reteno.userNotificationService.coldStartNotificationResponse {
				Reteno.userNotificationService.coldStartNotificationResponse = nil
				promise.resolve(
					ExpoRetenoSdkModule.normalizeUserInfo(
						response.notification.request.content.userInfo
					)
				)
				return
			}

			promise.resolve(nil)
		}
		
    // User information
		AsyncFunction("updateUserAttributes") { (payload: [String: Any], promise: Promise) -> Void in
			let externalUserId = payload["externalUserId"] as? String;
			
			do {
				let requestPayload = try RetenoUserAttributes.buildSetUserAttributesPayload(payload: payload);
				
				Reteno.updateUserAttributes(
					externalUserId: externalUserId,
					userAttributes: requestPayload.userAttributes,
					subscriptionKeys: requestPayload.subscriptionKeys,
					groupNamesInclude: requestPayload.groupNamesInclude,
					groupNamesExclude: requestPayload.groupNamesExclude
				);
				let res:[String:Bool] = ["success":true];
				
				promise.resolve(res);
			} catch {
				promise.reject("100", "Reteno iOS SDK Error");
			}
		}
		
		AsyncFunction("updateAnonymousUserAttributes") { (payload: [String: Any], promise: Promise) -> Void in
			do {
				let anonymousUser = try RetenoUserAttributes.buildSetAnonymousUserAttributesPayload(payload: payload)
				
				Reteno.updateAnonymousUserAttributes(userAttributes: anonymousUser)
				promise.resolve(true)
			} catch {
				promise.reject("100", "Reteno iOS SDK setAnonymousUserAttributes Error");
			}
		}
		
		AsyncFunction("updateMultiAccountUserAttributes") { (
			payload: [String: Any],
			accountSuffix: String?,
			promise: Promise
		) -> Void in
			let externalUserId = payload["externalUserId"] as? String;
			
			do {
				let requestPayload = try RetenoUserAttributes.buildSetUserAttributesPayload(payload: payload);
				Reteno.updateMultiAccountUserAttributes(
					externalUserId: externalUserId,
					userAttributes: requestPayload.userAttributes,
					subscriptionKeys: requestPayload.subscriptionKeys,
					groupNamesInclude: requestPayload.groupNamesInclude,
					groupNamesExclude: requestPayload.groupNamesExclude,
					accountSuffix: getStringOrNil(input: accountSuffix)
				);
				let res:[String:Bool] = ["success":true];
				
				promise.resolve(res);
			} catch {
				promise.reject("100", "Reteno iOS SDK Error");
			}
		}
		
    // User behaviour
		AsyncFunction("logEvent") { (payload: [String: Any], promise: Promise) -> Void in
			do {
				let requestPayload = try RetenoEvent.buildEventPayload(payload: payload);
				
				Reteno.logEvent(
					eventTypeKey: requestPayload.eventName,
					date: requestPayload.date,
					parameters: requestPayload.parameters,
					forcePush: requestPayload.forcePush
				);
				
				promise.resolve(["success":true]);
			} catch {
				promise.reject("100", "Reteno iOS SDK Error");
			}
		}
		
		AsyncFunction("logScreenView") { (screenName: String, promise: Promise) -> Void in
			Reteno.logEvent(
				eventTypeKey: "screenView",
				date: Date(),
				parameters: [Event.Parameter(name: "screenView", value: screenName)],
			);
			
			promise.resolve(["success":true]);
		}
		
		AsyncFunction("forcePushData") { (promise: Promise) -> Void in
			Reteno.logEvent(
				eventTypeKey: "",
				date: Date(),
				parameters: [],
				forcePush: true
			);
			
			promise.resolve(["success":true]);
		}
		
    // Recommendations
		AsyncFunction("getRecommendations") { (payload: [String: Any], promise: Promise) -> Void in
			guard let recomVariantId = payload["recomVariantId"] as? String,
						let productIds = payload["productIds"] as? [String],
						let categoryId = payload["categoryId"] as? String,
						let filters = payload["filters"] as? [NSDictionary],
						let fields = payload["fields"] as? [String] else {
				
				promise.reject("100", "Reteno iOS SDK Error: Invalid payload")
				return
			}
			
			var recomFilters: [RecomFilter]? = nil
			if let filters = filters as? [[String: Any]] {
				recomFilters = filters.compactMap { dict in
					guard let name = dict["name"] as? String, let values = dict["values"] as? [String] else {
						return nil
					}
					return RecomFilter(name: name, values: values)
				}
			}
			
			Reteno.recommendations().getRecoms(
				recomVariantId: recomVariantId,
				productIds: productIds,
				categoryId: categoryId,
				filters: recomFilters,
				fields: fields
			) { (result: Result<[Recommendation], Error>) in
				switch result {
				case .success(let recommendations):
					let serializedRecommendations = recommendations.map { recommendation in
						return [
							"productId": 	recommendation.productId,
							"name": 				recommendation.name,
							"description": recommendation.description ?? "",
							"imageUrl": 		recommendation.imageUrl?.absoluteString ?? "",
							"price": 			recommendation.price
						]
					}
					promise.resolve(serializedRecommendations)
					
				case .failure(_):
					promise.reject("100", "Reteno iOS SDK getRecommendations Error")
				}
			}
		}
		
		AsyncFunction("logRecommendationEvent") { (payload: [String: Any], promise: Promise) -> Void in
			guard let recomVariantId = payload["recomVariantId"] as? String,
						let impressions = payload["impressions"] as? [[String: Any]],
						let clicks = payload["clicks"] as? [[String: Any]],
						let forcePush = payload["forcePush"] as? Bool else {
				
				promise.reject("100", "Reteno iOS SDK logRecommendationEvent Error")
				return
			}
			
			var impressionEvents: [RecomEvent] = []
			var clickEvents: [RecomEvent] = []
			
			for impression in impressions {
				let productId = impression["productId"] as? String
				impressionEvents.append(RecomEvent(date: Date(), productId: productId ?? ""))
			}
			
			for click in clicks {
				let productId = click["productId"] as? String
				clickEvents.append(RecomEvent(date: Date(), productId: productId ?? ""))
			}
			
			Reteno.recommendations().logEvent(
				recomVariantId: recomVariantId,
				impressions: impressionEvents,
				clicks: clickEvents,
				forcePush: forcePush
			)
			
			let res: [String: Bool] = ["success": true]
			promise.resolve(res)
		}

    // In-App messages
		AsyncFunction("pauseInAppMessages") { (state: Bool, promise: Promise) -> Void in
			Reteno.pauseInAppMessages(isPaused: state);
			promise.resolve(true)
		}
		
		Function("setInAppLifecycleCallback") { () -> Void in
			Reteno.addInAppStatusHandler { inAppMessageStatus in
				switch inAppMessageStatus {
				case .inAppShouldBeDisplayed:
					self.sendEvent(RetenoExpoEvent.beforeInAppDisplay.value, [:])
				case .inAppIsDisplayed:
					self.sendEvent(RetenoExpoEvent.onInAppDisplay.value, [:])
			case .inAppShouldBeClosed(let action):
				self.sendEvent(RetenoExpoEvent.beforeInAppClose.value, [
					"closeAction": ExpoRetenoSdkModule.closeActionName(action),
					"isCloseButtonClicked": action.isCloseButtonClicked,
					"isButtonClicked": action.isButtonClicked,
					"isOpenUrlClicked": action.isOpenUrlClicked
				])
				case .inAppIsClosed(let action):
				self.sendEvent(RetenoExpoEvent.afterInAppClose.value, [
					"closeAction": ExpoRetenoSdkModule.closeActionName(action),
					"isCloseButtonClicked": action.isCloseButtonClicked,
					"isButtonClicked": action.isButtonClicked,
					"isOpenUrlClicked": action.isOpenUrlClicked
				])
				case .inAppReceivedError(let error):
				self.sendEvent(RetenoExpoEvent.onInAppError.value, ["errorMessage": error])
				}
			}
		}

    Function("setInAppMessagesPauseBehaviour") { (state: String) -> Void in
			if(state.lowercased() == "skip") {
				Reteno.setInAppMessagesPauseBehaviour(pauseBehaviour: .skipInApps )
				return
			}
			
			if(state.lowercased() == "postpone") {
				Reteno.setInAppMessagesPauseBehaviour(pauseBehaviour: .postponeInApps )
				return
			}
    }

    // App inbox messages
		
		AsyncFunction("getAppInboxMessages") { (payload: [String: Any?], promise: Promise) -> Void in
			let page = payload["page"] as? Int
			let pageSize = payload["pageSize"] as? Int
			let statusString = payload["status"] as? String
			
			let status: AppInboxMessagesStatus? = {
				switch statusString?.uppercased() {
				case "OPENED":
					return .opened
				case "UNOPENED":
					return .unopened
				default:
					return nil
				}
			}()
			
			Reteno.inbox().downloadMessages(page: page, pageSize: pageSize, status: status) { result in
				switch result {
				case .success(let response):
					let messages = response.messages.map { message in
						return [
							"id": message.id,
							"createdDate": message.createdDate?.timeIntervalSince1970 as Any,
							"title": message.title as Any,
							"content": message.content as Any,
							"imageURL": message.imageURL?.absoluteString as Any,
							"linkURL": message.linkURL?.absoluteString as Any,
							"isNew": message.isNew,
						]
					}
					promise.resolve(["messages": messages, "totalPages": response.totalPages as Any])
					
				case .failure(let error):
					print("[ERROR] Download messages: \(error)")
					promise.reject("100", "Reteno iOS SDK downloadMessages Error")
				}
			}
		}
		
		Function("startListeningForUnreadMessages") { () -> Void in
			Reteno.inbox().onUnreadMessagesCountChanged = { count in
				self.sendEvent(
					RetenoExpoEvent.unreadMessagesCount.value,
					["count": count]
				)
			}
		}

		AsyncFunction("unsubscribeMessagesCountChanged") { (promise: Promise) -> Void in
			Reteno.inbox().onUnreadMessagesCountChanged = nil
			promise.resolve(nil)
		}

		AsyncFunction("unsubscribeAllMessagesCountChanged") { (promise: Promise) -> Void in
			Reteno.inbox().onUnreadMessagesCountChanged = nil
			promise.resolve(nil)
		}
		
		AsyncFunction("markAsOpened") { (messageIds: [String], promise: Promise) -> Void in
			Reteno.inbox().markAsOpened(messageIds: messageIds) { result in
				switch result {
				case .success:
					promise.resolve(true)
				case .failure(let error):
					print("[ERROR] markAsOpened(): \(error)")
					promise.reject("100", "Reteno iOS SDK markAsOpened Error")
				}
			}
		}
		
		AsyncFunction("markAllAsOpened") { (promise: Promise) -> Void in
			Reteno.inbox().markAllAsOpened { result in
				switch result {
				case .success:
					promise.resolve(true)
				case .failure(let error):
					print("[ERROR] markAllAsOpened(): \(error)")
					promise.reject("100", "Reteno iOS SDK markAllAsOpened Error")
				}
			}
		}
		
		AsyncFunction("getAppInboxMessagesCount") { (promise: Promise) -> Void in
			Reteno.inbox().getUnreadMessagesCount { result in
				switch result {
				case .success(let unreadCount):
					promise.resolve(unreadCount)
				case .failure(let error):
					print("[ERROR] getAppInboxMessagesCount(): \(error)")
					promise.reject("100", "Reteno iOS SDK getAppInboxMessagesCount Error")
				}
			}
		}

    // Ecommerce events
		AsyncFunction("logEcomEventProductViewed", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let data = RetenoEcomEvent.buildProductDataFromPayload(payload as [String : Any]) else {
					promise.reject("Payload Error", "Payload cannot be null")
					return
			}
			
			do {
					Reteno.ecommerce().logEvent(type: .productViewed(product: data.product, currencyCode: data.currencyCode),
																			date: Date(),
																			forcePush: true)
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		AsyncFunction("logEcomEventProductCategoryViewed", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let category = RetenoEcomEvent.buildProductCategoryDataFromPayload(payload as [String : Any]) else {
						promise.reject("Payload Error", "Payload cannot be null")
							return
					}
					
					do {
							Reteno.ecommerce().logEvent(type: .productCategoryViewed(category: category),
																					date: Date(),
																					forcePush: true)
						promise.resolve(["success": true])
					} catch {
						promise.reject("Reteno iOS SDK Error", error.localizedDescription)
					}
		})
		
		AsyncFunction("logEcomEventProductAddedToWishlist", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let data = RetenoEcomEvent.buildProductDataFromPayload(payload as [String : Any]) else {
				promise.reject("Payload Error", "Payload cannot be null")
				return
			}
			
			do {
				Reteno.ecommerce().logEvent(type: .productAddedToWishlist(product: data.product, currencyCode: data.currencyCode),
																		date: Date(),
																		forcePush: true)
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		AsyncFunction("logEcomEventCartUpdated", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let data = RetenoEcomEvent.buildCartUpdatedDataFromPayload(payload as [String : Any]) else {
				promise.reject("Payload Error", "Payload cannot be null")
					return
			}
			
			do {
					Reteno.ecommerce().logEvent(type: .cartUpdated(
							cartId: data.cartId,
							products: data.products,
							currencyCode: data.currencyCode
					),
																			date: Date(),
																			forcePush: true)
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		AsyncFunction("logEcomEventOrderCreated", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let data = RetenoEcomEvent.buildOrderDataFromPayload(payload as [String : Any]) else {
				promise.reject("Payload Error", "Payload cannot be null")
				return
			}
			do {
				Reteno.ecommerce().logEvent(type: .orderCreated(order: data.order, currencyCode: data.currencyCode),
																		date: Date(),
																		forcePush: true)
				
				
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		AsyncFunction("logEcomEventOrderUpdated", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let data = RetenoEcomEvent.buildOrderDataFromPayload(payload as [String : Any]) else {
				promise.reject("Payload Error", "Payload cannot be null")
				return
			}
			
			do {
				Reteno.ecommerce().logEvent(type: .orderUpdated(order: data.order, currencyCode: data.currencyCode),
																		date: Date(),
																		forcePush: true)
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		AsyncFunction("logEcomEventOrderDelivered", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let externalOrderId = RetenoEcomEvent.buildOrderExternalIdFromPayload(payload as [String : Any]) else {
				promise.reject("Payload Error", "Payload cannot be null")
					return
			}
			
			do {
					Reteno.ecommerce().logEvent(type: .orderDelivered(externalOrderId: externalOrderId))
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		AsyncFunction("logEcomEventOrderCancelled", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let externalOrderId = RetenoEcomEvent.buildOrderExternalIdFromPayload(payload as [String : Any]) else {
				promise.reject("Payload Error", "Payload cannot be null")
				return
			}
			
			do {
				Reteno.ecommerce().logEvent(type: .orderCancelled(externalOrderId: externalOrderId),
																		date: Date(),
																		forcePush: true)
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		AsyncFunction("logEcomEventSearchRequest", { ( payload: [String: Any?], promise: Promise ) -> Void in
			guard let data = RetenoEcomEvent.buildSearchRequestDataFromPayload(payload as [String : Any]) else {
				promise.reject("Payload Error", "Payload cannot be null")
				return
			}
			do {
				Reteno.ecommerce().logEvent(type: .searchRequest(query: data.searchQuery, isFound: data.isFound))
				promise.resolve(["success": true])
			} catch {
				promise.reject("Reteno iOS SDK Error", error.localizedDescription)
			}
		})
		
		// TODO: should it be refactored to default getter/setter?
		// -------------------------------------------------------
		AsyncFunction("setAutoOpenLinks") { (state: Bool, promise: Promise) -> Void in
				ExpoRetenoSdkModule.autoOpenLinks = state
				promise.resolve(true)
		}

		AsyncFunction("getAutoOpenLinks") { (promise: Promise) -> Void in
			promise.resolve(ExpoRetenoSdkModule.autoOpenLinks)
		}
		// -------------------------------------------------------
	}

	private static func parseLifecycleTrackingOptions(_ value: Any?) -> (
		appLifecycleEnabled: Bool,
		foregroundLifecycleEnabled: Bool,
		pushSubscriptionEnabled: Bool,
		sessionStartEventsEnabled: Bool,
		sessionEndEventsEnabled: Bool
	)? {
		guard let value else { return nil }

		if let optionString = value as? String {
			switch optionString.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
			case "ALL":
				return (true, true, true, true, true)
			case "NONE":
				return (false, false, false, false, false)
			default:
				return nil
			}
		}

		guard let payload = value as? [String: Any] else {
			return nil
		}

		let legacySessionEventsEnabled = payload["sessionEventsEnabled"] as? Bool ?? true
		let sessionEndEventsEnabled: Bool
		if let explicit = payload["sessionEndEventsEnabled"] as? Bool {
			sessionEndEventsEnabled = explicit
		} else if payload["sessionEventsEnabled"] != nil {
			sessionEndEventsEnabled = legacySessionEventsEnabled
		} else {
			sessionEndEventsEnabled = false
		}

		return (
			payload["appLifecycleEnabled"] as? Bool ?? true,
			payload["foregroundLifecycleEnabled"] as? Bool ?? false,
			payload["pushSubscriptionEnabled"] as? Bool ?? true,
			payload["sessionStartEventsEnabled"] as? Bool ?? legacySessionEventsEnabled,
			sessionEndEventsEnabled
		)
	}

	private static func installFCMBridgeIfAvailable() {
		guard !fcmBridgeInstalled else { return }
		guard NSClassFromString("FIRMessaging") != nil else {
			NSLog("[Reteno] iosDeviceTokenHandlingMode='manual': FIRMessaging not found at runtime. Provide the push token via setDeviceToken().")
			return
		}
		fcmBridgeInstalled = true
		fcmTokenObserver = NotificationCenter.default.addObserver(
			forName: Notification.Name("com.firebase.messaging.notif.fcm-token-refreshed"),
			object: nil,
			queue: .main
		) { _ in
			ExpoRetenoSdkModule.forwardFCMTokenToReteno()
		}
		forwardFCMTokenToReteno()
	}

	private static func forwardFCMTokenToReteno() {
		guard
			let fmClass = NSClassFromString("FIRMessaging") as? NSObject.Type,
			let messaging = fmClass.perform(NSSelectorFromString("messaging"))?.takeUnretainedValue() as? NSObject,
			let token = messaging.value(forKey: "FCMToken") as? String,
			!token.isEmpty
		else { return }
		Reteno.userNotificationService.processRemoteNotificationsToken(token)
	}

	// Called from initialize() after Reteno.start() / Reteno.delayedSetup() to ensure
	// handlers are registered on a fully-initialized SDK instance (mirrors setupRetenoCallbacks()
	// in the React Native SDK).
	private func setupRetenoCallbacks() {
		Reteno.addLinkHandler { [weak self] linkInfo in
			guard let self else { return }
			var eventData: [String: Any] = [
				"customData": linkInfo.customData as Any,
				"url": linkInfo.url?.absoluteString as Any
			]

			switch linkInfo.source {
			case .inAppMessage:
				eventData["source"] = "inAppMessage"
			case .pushNotification:
				eventData["source"] = "pushNotification"
			@unknown default:
				break
			}

			self.sendEvent(
				RetenoExpoEvent.inAppCustomDataReceived.value,
				["body": eventData]
			)
			if ExpoRetenoSdkModule.autoOpenLinks, let url = linkInfo.url {
				UIApplication.shared.open(url)
			}
		}

		Reteno.userNotificationService.didReceiveNotificationUserInfo = { [weak self] userInfo in
			guard let self else { return }
			self.sendEvent(
				RetenoExpoEvent.onPushNotificationReceived.value,
				userInfo as! [String: Any?]
			)
		}

		Reteno.userNotificationService.didReceiveNotificationResponseHandler = { [weak self] response in
			let userInfo = response.notification.request.content.userInfo
			guard let self else {
				ExpoRetenoSdkModule.storePendingInitialNotification(userInfo)
				return
			}

			// Native SDK initialization does not guarantee that JavaScript has subscribed yet.
			// Buffer the click only when the event cannot currently be delivered to JavaScript.
			if !self.hasPushClickListener {
				ExpoRetenoSdkModule.storePendingInitialNotification(userInfo)
			}
			self.sendEvent(
				RetenoExpoEvent.onPushNotificationClicked.value,
				userInfo as! [String: Any?]
			)
		}

		Reteno.userNotificationService.notificationActionHandler = { [weak self] userInfo, action in
			guard let self else { return }
			self.sendEvent(
				RetenoExpoEvent.onPushButtonClicked.value,
				[
					"userInfo": userInfo,
					"actionId": action.actionId,
					"customData": action.customData as Any,
					"actionLink": action.link as Any
				]
			)
		}
	}

	@objc
	func handleLinkReceived(_ notification: Notification) {
			guard let userInfo = notification.userInfo else { return }
		sendEvent(
			RetenoExpoEvent.inAppCustomDataReceived.value,
			["body": userInfo]
		)
	}
	
private static func closeActionName(_ action: InAppMessageAction) -> String {
		if action.isCloseButtonClicked { return "CLOSE_BUTTON" }
		if action.isButtonClicked { return "BUTTON" }
		if action.isOpenUrlClicked { return "OPEN_URL" }
		return "UNKNOWN"
	}

	@objc
		func getStringOrNil(input userInput: String?) -> String {
			let value = (userInput ?? "").isEmpty ? "" : String(userInput ?? "")
			return String(value)
		}
	}
