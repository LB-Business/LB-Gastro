#if GASTRO_XTOOL_TEST
import UIKit

// Local-device test build only. Keep the API inbox, but do not request APNs
// permissions, register FCM credentials, or alter the production push setup.
extension Notification.Name {
    static let ownerPush = Notification.Name("LBGastro.ownerPush")
    static let ownerPushToken = Notification.Name("LBGastro.ownerPushToken")
}
final class PushBridge: NSObject, UIApplicationDelegate {
    @MainActor static let shared = PushState()
}
@MainActor final class PushState {
    var opened = false
    var lastError: String? = "Los avisos push están deshabilitados en esta compilación de prueba con xtool."
    func registration(ask: Bool) async throws -> String? { nil }
    func clear() { opened = false }
}
#else
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseMessaging

extension Notification.Name {
    static let ownerPush = Notification.Name("LBGastro.ownerPush")
    static let ownerPushToken = Notification.Name("LBGastro.ownerPushToken")
}
final class PushBridge: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    @MainActor static let shared = PushState()
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey:Any]? = nil) -> Bool {
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self
        // Token generation is enabled only during an authenticated owner session.
        Messaging.messaging().isAutoInitEnabled = false
        return true
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
        Task { @MainActor in Self.shared.apnsReady = true; NotificationCenter.default.post(name:.ownerPushToken,object:nil) }
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in Self.shared.apnsReady = false; Self.shared.lastError = "No se pudo registrar este iPhone para avisos." }
    }
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        NotificationCenter.default.post(name:.ownerPushToken,object:nil)
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions)->Void) {
        NotificationCenter.default.post(name:.ownerPush,object:false)
        completionHandler([.banner,.sound,.badge])
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping ()->Void) {
        Task { @MainActor in Self.shared.opened = true; NotificationCenter.default.post(name:.ownerPush,object:true) }
        completionHandler()
    }
}
@MainActor final class PushState {
    var apnsReady = false, opened = false
    var lastError: String?
    func registration(ask: Bool) async throws -> String? {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let status = settings.authorizationStatus
        var allowed = status == .authorized || status == .provisional || status == .ephemeral
        if ask && status == .notDetermined { allowed = try await center.requestAuthorization(options:[.alert,.sound,.badge]) }
        guard allowed else { if ask { lastError = "Habilitá Notificaciones de LB Gastro en Ajustes de iOS." }; return nil }
        Messaging.messaging().isAutoInitEnabled = true
        if !apnsReady { UIApplication.shared.registerForRemoteNotifications() }
        // APNs callback may arrive later; the store retries on that event.
        guard apnsReady else { return nil }
        return try await withCheckedThrowingContinuation { c in
            Messaging.messaging().token { token,error in
                if let error = error { c.resume(throwing:error) } else { c.resume(returning:token) }
            }
        }
    }
    func clear() {
        opened = false; apnsReady = false; lastError = nil
        Messaging.messaging().isAutoInitEnabled = false
        UIApplication.shared.unregisterForRemoteNotifications()
        UIApplication.shared.applicationIconBadgeNumber = 0
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        Messaging.messaging().deleteToken { _ in }
    }
}

#endif
