import SwiftUI

@main
@MainActor
struct LBGastroApp: App {
    @UIApplicationDelegateAdaptor(PushBridge.self) private var appDelegate
    @StateObject private var account = Account()
    var body: some Scene {
        WindowGroup {
            Group {
                if let token = account.token { HomeView(account:account,token:token).id(token) }
                else { LoginView(account:account) }
            }.tint(.gastroTeal).preferredColorScheme(.light)
        }
    }
}
