import SwiftUI
import Combine

@MainActor struct LoginView: View {
    @ObservedObject var account: Account
    @Environment(\.scenePhase) var phase
    @State private var user = ""
    @State private var password = ""
    @State private var remember = false
    @State private var showPassword = false
    @State private var autoAttempted = false
    @State private var showTemporary = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                VStack(alignment:.leading,spacing:12) {
                    Brand(size:76)
                    Text("LB Gastro").font(.largeTitle.weight(.heavy)).foregroundColor(.white)
                    Text("Tu negocio, desde donde estés.").foregroundColor(.white.opacity(0.75))
                }.frame(maxWidth:.infinity,alignment:.leading).padding(24).background(Color.gastroNavy).cornerRadius(25)
                Heading("Ingresá a tu cuenta")
                TextField("Usuario",text:$user).textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled().padding(14).background(.white).cornerRadius(12)
                HStack {
                    Group { if showPassword { TextField("Contraseña",text:$password) } else { SecureField("Contraseña",text:$password) } }.textContentType(.password).onSubmit { signIn() }
                    Button { showPassword.toggle() } label: { Image(systemName:showPassword ? "eye.slash":"eye") }.accessibilityLabel(showPassword ? "Ocultar contraseña":"Mostrar contraseña")
                }.padding(14).background(.white).cornerRadius(12)
                if Biometry.available { Toggle("Activar Face ID o Touch ID",isOn:$remember).tint(.gastroTeal); Sub("Solo en este teléfono") }
                if let message = account.message { Text(message).font(.subheadline).foregroundColor(.red) }
                PrimaryButton(title:"Ingresar",busy:account.busy,action:signIn)
                if Biometry.available && Biometry.enrolled {
                    Button { autoAttempted = true; Task { await account.biometricLogin() } } label: { Label("Ingresar con biometría",systemImage:"faceid").frame(maxWidth:.infinity) }.buttonStyle(.bordered).disabled(account.busy)
                }
                Text("LB CodeWorks").font(.footnote).foregroundColor(.gastroMuted).frame(maxWidth:.infinity)
            }.frame(maxWidth:440).padding(24).frame(maxWidth:.infinity)
        }.background(Color.gastroPaper.ignoresSafeArea())
        .onAppear { remember = Biometry.enrolled; autoLogin() }
        .onChange(of:phase) { _ in autoLogin() }
        .onChange(of:account.temporaryToken) { showTemporary = $0 != nil; if $0 != nil { password = "" } }
        .sheet(isPresented:$showTemporary,onDismiss:{ if account.temporaryToken != nil { Task { await account.cancelTemporary() } } }) { PasswordView(account:account,temporary:true) }
    }
    private func signIn() { autoAttempted = true; Task { await account.login(user,password,remember:remember); password = "" } }
    private func autoLogin() {
        guard phase == .active, !autoAttempted, !account.busy, user.isEmpty, password.isEmpty, Biometry.enrolled, Biometry.available else { return }
        autoAttempted = true; Task { await account.biometricLogin() }
    }
}
@MainActor struct PasswordView: View {
    @ObservedObject var account: Account
    var temporary = false
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var next = ""
    @State private var confirm = ""
    @State private var error: String? = nil
    @State private var busy = false
    var body: some View {
        NavigationView {
            Form {
                Section { Text(temporary ? "Tu contraseña es temporal. Actualizala para continuar." : "Se cerrarán tus sesiones al confirmar.") }
                Section("Nueva contraseña (mín. 12 caracteres)") {
                    if !temporary { SecureField("Contraseña actual",text:$current).textContentType(.password) }
                    SecureField("Nueva contraseña",text:$next).textContentType(.newPassword)
                    SecureField("Confirmar contraseña",text:$confirm).textContentType(.newPassword)
                }
                if let error = error { Text(error).foregroundColor(.red) }
                Section { PrimaryButton(title:"Cambiar contraseña",busy:busy) { Task { await submit() } } }
            }.navigationTitle(temporary ? "Creá una contraseña":"Cambiar contraseña").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cancelar") { dismiss() }.disabled(busy) } }
        }.interactiveDismissDisabled(busy || temporary)
    }
    private func submit() async {
        busy = true; defer { busy = false }
        do { try await account.changePassword(current:current,next:next,confirm:confirm); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
