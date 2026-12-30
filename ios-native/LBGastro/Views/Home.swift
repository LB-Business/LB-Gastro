import SwiftUI
import Combine

enum HomeSheet: String, Identifiable { case shifts, export, password, filters; var id: String { rawValue } }
@MainActor struct HomeView: View {
    @StateObject private var store: OwnerStore
    @Environment(\.scenePhase) private var phase
    @State private var sheet: HomeSheet? = nil
    @State private var confirmLogout = false
    init(account: Account,token: String) { _store = StateObject(wrappedValue:OwnerStore(account:account,token:token)) }
    var body: some View {
        NavigationView {
            TabView(selection:Binding(get:{store.tab},set:{store.select($0)})) {
                screen(.general).tag(OwnerTab.general).tabItem { Label("General",systemImage:"square.grid.2x2") }
                screen(.sales).tag(OwnerTab.sales).tabItem { Label("Ventas",systemImage:"chart.bar") }
                screen(.orders).tag(OwnerTab.orders).tabItem { Label("Pedidos",systemImage:"doc.text") }
                screen(.notices).tag(OwnerTab.notices).tabItem { Label("Avisos",systemImage:"bell") }.badge(store.unread)
                screen(.stock).tag(OwnerTab.stock).tabItem { Label("Stock",systemImage:"shippingbox") }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.principal) {
                    HStack(spacing:8) {
                        Brand(size:33)
                        VStack(alignment:.leading,spacing:1) {
                            #if GASTRO_XTOOL_TEST
                            Text("LB Gastro · Prueba").font(.headline).foregroundColor(.gastroNavy)
                            #else
                            Text("LB Gastro").font(.headline).foregroundColor(.gastroNavy)
                            #endif
                            Text(store.business).font(.caption2).foregroundColor(.gastroMuted).lineLimit(1)
                        }
                    }.accessibilityElement(children:.combine)
                }
                ToolbarItem(placement:.navigationBarLeading) {
                    Button { Task { await store.load(force:true) } } label: { Image(systemName:"arrow.clockwise") }.disabled(store.loading || store.moreLoading).accessibilityLabel("Actualizar")
                }
                ToolbarItem(placement:.navigationBarTrailing) {
                    Menu {
                        Button { sheet = .shifts } label: { Label("Turnos de caja",systemImage:"clock") }
                        Button { sheet = .export } label: { Label("Exportar ventas a Excel",systemImage:"square.and.arrow.up") }
                        Button { sheet = .password } label: { Label("Cambiar contraseña",systemImage:"lock") }
                        Button(role:.destructive) { confirmLogout = true } label: { Label("Cerrar sesión",systemImage:"rectangle.portrait.and.arrow.right") }
                    } label: { Image(systemName:"ellipsis.circle").accessibilityLabel("Cuenta") }
                }
            }
        }.navigationViewStyle(.stack)
        .sheet(item:$sheet) { selection in
            switch selection {
            case .shifts: CashShiftsView(store:store)
            case .export: ExportView(store:store)
            case .password: PasswordView(account:store.account)
            case .filters: OrderFiltersView(store:store,draft:store.filters)
            }
        }
        .confirmationDialog("¿Cerrar sesión?",isPresented:$confirmLogout,titleVisibility:.visible) {
            Button("Cerrar sesión",role:.destructive) { Task { await store.account.end() } }
            Button("Cancelar",role:.cancel) {}
        }
        .task {
            store.foreground = phase == .active
            if PushBridge.shared.opened { PushBridge.shared.opened = false; store.select(.notices) }
            await store.poll()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds:15_000_000_000)
                if Task.isCancelled { break }; await store.poll()
            }
        }
        .onChange(of:phase) { p in store.foreground = p == .active; if p == .active { Task { await store.poll() } } }
        .onReceive(NotificationCenter.default.publisher(for:.ownerPush).receive(on:RunLoop.main)) { n in
            if n.object as? Bool == true { PushBridge.shared.opened = false; store.select(.notices) }
            Task { await store.loadNotices() }
        }
        .onReceive(NotificationCenter.default.publisher(for:.ownerPushToken).receive(on:RunLoop.main)) { _ in Task { await store.push() } }
    }
    @ViewBuilder private func screen(_ tab: OwnerTab) -> some View {
        if store.tab == tab {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:12) {
                    if tab == .sales { DateControls(store:store) }
                    if tab == .orders {
                        HStack {
                            VStack(alignment:.leading,spacing:4) {
                                Text(store.filters.label).font(.headline)
                                if store.filters.period == "custom" { Sub(AR.format(store.filters.from,"dd/MM/yyyy") + " – " + AR.format(store.filters.to,"dd/MM/yyyy")) }
                                if ["today","week","month"].contains(store.filters.period) { Sub(AR.format(store.filters.anchor,"dd/MM/yyyy")) }
                            }
                            Spacer()
                            Button { sheet = .filters } label: { Label("Filtros",systemImage:"slider.horizontal.3") }.buttonStyle(.bordered)
                            if store.filters.filtered { Button { store.apply(OrderFilters()) } label: { Image(systemName:"xmark.circle") }.accessibilityLabel("Quitar filtros") }
                        }
                    }
                    if tab == .notices { NoticesView(store:store) }
                    else {
                        if store.loading { ProgressView().frame(maxWidth:.infinity) }
                        if let error = store.error {
                            ErrorBox(message:store.data == nil ? error : "No se pudo actualizar. Mostrando la última consulta.\n" + error,retry:{ Task { await store.load(force:true) } })
                        }
                        if let d = store.data {
                            if tab != .stock {
                                Label(store.error == nil ? "Consulta actualizada" + (store.checked.map { " · " + AR.format($0,"HH:mm") } ?? ""):"Última consulta guardada en esta sesión",systemImage:store.error == nil ? "checkmark.icloud":"icloud.slash").font(.caption.bold()).foregroundColor(store.error == nil ? .gastroTeal:.red)
                                Sub("Último movimiento recibido: " + AR.time(d.string("lastReceivedAt")))
                            }
                            switch tab {
                            case .general: OverviewView(store:store,d:d,openShifts:{ sheet = .shifts })
                            case .sales: ReportView(store:store,d:d)
                            case .orders: OrdersView(store:store,d:d)
                            case .stock: InventoryView(d:d)
                            case .notices: EmptyView()
                            }
                        } else if !store.loading && store.error == nil { EmptyBox(message:"Sin información disponible.",icon:"icloud") }
                    }
                }.padding(16)
            }.background(Color.gastroPaper.ignoresSafeArea()).refreshable { await store.load(force:true) }
        } else { Color.gastroPaper }
    }
}
struct ExportItem: Identifiable { let url: URL; var id: URL { url } }
@MainActor struct ExportView: View {
    @ObservedObject var store: OwnerStore
    @Environment(\.dismiss) private var dismiss
    @State private var from = Period.month.start(AR.today)
    @State private var to = AR.today
    @State private var busy = false
    @State private var error: String? = nil
    @State private var share: ExportItem? = nil
    @State private var exportedURL: URL?
    var body: some View {
        NavigationView {
            Form {
                Section("Exportar ventas a Excel") {
                    DatePicker("Desde",selection:$from,in:AR.earliest...store.today,displayedComponents:.date)
                    DatePicker("Hasta",selection:$to,in:AR.earliest...store.today,displayedComponents:.date)
                }
                if let error = error { Text(error).foregroundColor(.red) }
                PrimaryButton(title:"Descargar y compartir Excel",busy:busy) { Task { await export() } }.disabled(from > to)
            }.navigationTitle("Exportar ventas").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cerrar") { dismiss() }.disabled(busy) } }
        }.environment(\.calendar,AR.calendar).environment(\.timeZone,AR.zone)
        .interactiveDismissDisabled(busy)
        .sheet(item:$share,onDismiss:cleanup) { ShareSheet(url:$0.url) }
        .onDisappear { if share == nil { cleanup() } }
    }
    private func export() async {
        busy = true; error = nil; defer { busy = false }
        do {
            let bytes = try await store.api.excel(store.token,from:AR.day(from),to:AR.day(to))
            guard store.active else { return }
            cleanup()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let file = folder.appendingPathComponent("LB-Gastro-\(AR.day(from))-\(AR.day(to)).xlsx")
            try bytes.write(to:file,options:[.atomic,.completeFileProtection])
            exportedURL = file; share = ExportItem(url:file)
        } catch { self.error = await store.fail(error) }
    }
    private func cleanup() {
        if let u = exportedURL { try? FileManager.default.removeItem(at:u.deletingLastPathComponent()); exportedURL = nil }
    }
}
