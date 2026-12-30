import Foundation
import Combine
import LocalAuthentication
import Security

struct SavedSession: Codable {
    let username: String, token: String, expiresAt: Date
}
enum Biometry {
    private static let service = "com.lbcodeworks.lbgastro.native-session"
    private static var key: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,
         kSecAttrAccount as String:"owner",kSecAttrSynchronizable as String:false]
    }
    static var available: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:nil) }
    static var enrolled: Bool { UserDefaults.standard.bool(forKey:"nativeBiometryEnrolled") }
    static func authenticate() async -> Bool {
        let c = LAContext(); c.localizedFallbackTitle = ""
        return (try? await c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,localizedReason:"Confirmá tu identidad para ingresar a LB Gastro")) == true
    }
    static func save(_ value: SavedSession) throws {
        clear()
        guard let control = SecAccessControlCreateWithFlags(nil,kSecAttrAccessibleWhenUnlockedThisDeviceOnly,.biometryCurrentSet,nil) else {
            throw APIError(status:0,message:"No se pudo proteger la sesión con biometría.")
        }
        var q = key; q[kSecAttrAccessControl as String] = control; q[kSecValueData as String] = try JSONEncoder().encode(value)
        guard SecItemAdd(q as CFDictionary,nil) == errSecSuccess else { throw APIError(status:0,message:"No se pudo guardar la sesión protegida.") }
        UserDefaults.standard.set(true,forKey:"nativeBiometryEnrolled")
    }
    static func read() async throws -> SavedSession {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos:.userInitiated).async {
                let c = LAContext(); c.localizedFallbackTitle = ""
                var q = key; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
                q[kSecUseAuthenticationContext as String] = c
                q[kSecUseOperationPrompt as String] = "Confirmá tu identidad para ingresar a LB Gastro"
                var result: CFTypeRef?
                let status = SecItemCopyMatching(q as CFDictionary,&result)
                guard status == errSecSuccess, let data = result as? Data else {
                    if status == errSecItemNotFound { clear() }
                    continuation.resume(throwing: APIError(status:0,message:"No se pudo verificar Face ID. Ingresá con tu contraseña.")); return
                }
                do { continuation.resume(returning:try JSONDecoder().decode(SavedSession.self,from:data)) }
                catch { clear(); continuation.resume(throwing:error) }
            }
        }
    }
    static func clear() {
        SecItemDelete(key as CFDictionary)
        UserDefaults.standard.removeObject(forKey:"nativeBiometryEnrolled")
    }
}

@MainActor final class Account: ObservableObject {
    let api = OwnerAPI()
    @Published private(set) var token: String?
    @Published var busy = false
    @Published var message: String?
    @Published var temporaryToken: String?
    private var temporaryPassword = ""
    private var ending = false
    func login(_ user: String, _ password: String, remember: Bool) async {
        guard !busy, !ending else { return }
        guard !user.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, !password.isEmpty else { message = "Completá tu usuario y contraseña."; return }
        busy = true; message = nil; defer { busy = false }
        do {
            let use = remember && Biometry.available
            if use { guard await Biometry.authenticate() else { message = "No se completó la verificación. Podés ingresar sin Face ID."; return } }
            let reply = try await api.login(user.trimmingCharacters(in:.whitespacesAndNewlines),password,remember:use)
            let newToken = reply.string("accessToken")
            guard !newToken.isEmpty else { throw APIError(status:0,message:"Sesión inválida.") }
            if reply.flag("mustChangePassword") { temporaryToken = newToken; temporaryPassword = password; return }
            // Clear the native stored token; any former Flutter token is not imported.
            if Biometry.enrolled, let old = try? await Biometry.read(), old.token != newToken { await api.logout(old.token) }
            Biometry.clear()
            if use {
                do {
                    guard let expires = AR.iso(reply.string("expiresAt")), expires > Date() else { throw APIError(status:0,message:"Vencimiento inválido.") }
                    try Biometry.save(SavedSession(username:user,token:newToken,expiresAt:expires))
                } catch { await api.logout(newToken); throw APIError(status:0,message:"No se pudo activar Face ID. Desmarcalo e ingresá de nuevo.") }
            }
            token = newToken
        } catch { message = error.localizedDescription }
    }
    func biometricLogin() async {
        guard !busy, !ending else { return }
        busy = true; message = nil; defer { busy = false }
        do {
            let saved = try await Biometry.read()
            guard saved.expiresAt > Date() else { Biometry.clear(); throw APIError(status:0,message:"Ingresá con tu contraseña para renovar la sesión.") }
            _ = try await api.json("overview",token:saved.token)
            token = saved.token
        } catch let e as APIError {
            if [401,403].contains(e.status) { Biometry.clear(); message = "La sesión ya no es válida." }
            else { message = e.message }
        } catch { message = error.localizedDescription }
    }
    func changePassword(current: String, next: String, confirm: String) async throws {
        guard next.count >= 12, next == confirm else { throw APIError(status:0,message:"Usá al menos 12 caracteres y confirmá la misma contraseña.") }
        guard let t = temporaryToken ?? token else { throw APIError(status:401,message:"Sesión vencida.") }
        try await api.password(t, temporaryToken != nil ? temporaryPassword : current, next)
        if temporaryToken != nil {
            temporaryToken = nil; temporaryPassword = ""; Biometry.clear(); await api.logout(t)
            message = "Contraseña actualizada. Ingresá con la nueva clave."
        } else { await end(message:"Contraseña actualizada. Ingresá de nuevo.") }
    }
    func cancelTemporary() async {
        let t = temporaryToken; temporaryToken = nil; temporaryPassword = ""
        message = "Debés cambiar tu contraseña temporal."
        if let t = t { await api.logout(t) }
    }
    func end(message: String? = nil) async {
        guard !ending else { return }; ending = true
        let old = token; token = nil; self.message = message; Biometry.clear()
        PushBridge.shared.clear()
        if let old = old { await api.logout(old) }
        ending = false
    }
    func expire(_ t: String) async { if token == t { await end(message:"Tu sesión venció. Ingresá de nuevo.") } }
}
