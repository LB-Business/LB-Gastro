import SwiftUI
import Combine

@MainActor struct InventoryView: View {
    let d: JSON
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Heading("Stock disponible")
            Sub("Existencias por caja · consulta de solo lectura")
            if d.rows("devices").isEmpty { EmptyBox(message:"Todavía no hay cajas activas vinculadas.",icon:"shippingbox") }
            ForEach(Array(d.rows("devices").enumerated()),id:\.offset) { _,device in
                InventoryDevice(device:device)
            }
        }
    }
}
@MainActor struct InventoryDevice: View {
    let device: JSON
    private var items: [JSON] { device.rows("items").sorted { ($0.string("category"),$0.string("name")) < ($1.string("category"),$1.string("name")) } }
    private func low(_ item: JSON) -> Bool {
        guard let q = item.number("quantity") else { return false }
        return q == 0 || (item.number("threshold").map { q <= $0 } ?? false)
    }
    var body: some View {
        let rows = items, isStale = (device["stale"] as? Bool) != false
        Card {
            Label(device.string("deviceId","Caja"),systemImage:isStale ? "icloud.slash":"checkmark.icloud").font(.headline).foregroundColor(isStale ? .red:.gastroTeal)
            Sub(device.present("receivedAt") ? "Actualizado: " + AR.time(device.string("receivedAt")) : "Sin actualización de inventario confirmada")
            if isStale { Text("Puede estar desactualizado.").font(.caption).foregroundColor(.red) }
            let count = rows.filter(low).count
            if count > 0 { Text("\(count) insumos o productos con stock bajo o agotado").font(.caption.bold()).foregroundColor(.red) }
            Divider()
            if rows.isEmpty { Sub("No hay existencias informadas. Actualizá y sincronizá la caja.") }
            ForEach(rows.indices,id:\.self) { i in
                let p = rows[i], quantity = p.number("quantity")
                if i == 0 || p.string("category") != rows[i-1].string("category") {
                    Text(p.string("category").isEmpty ? "Inventario":p.string("category")).font(.caption.bold()).foregroundColor(.gastroMuted).padding(.top,5)
                }
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(p.string("name","Producto")).fontWeight(.semibold)
                        if low(p) { Text(quantity == 0 ? "Agotado":"Stock bajo").font(.caption).foregroundColor(.red) }
                    }
                    Spacer()
                    Text(quantity.map { AR.quantity($0)+" u." } ?? "Sin cargar").bold().foregroundColor(quantity == nil ? .gastroMuted : low(p) ? .red:.gastroTeal)
                }
                if i < rows.count-1 { Divider() }
            }
        }
    }
}
func noticeIcon(_ kind: String) -> String {
    switch kind {
    case "out_of_stock": return "cart.badge.minus"
    case "shift_opened","shift_closed": return "clock"
    case "cash_difference": return "banknote"
    case "shift_overdue": return "clock.badge.exclamationmark"
    case "device_offline": return "icloud.slash"
    case "order_edited": return "square.and.pencil"
    case "order_voided": return "xmark.circle"
    default: return "bell"
    }
}
@MainActor struct NoticesView: View {
    @ObservedObject var store: OwnerStore
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack { Heading("Notificaciones"); Spacer()
                if store.unread > 0 { Button("Marcar todas") { Task { await store.mark() } }.font(.subheadline).disabled(store.noticeLoading) }
            }
            Card {
                #if GASTRO_XTOOL_TEST
                Label("Compilación de prueba · avisos push no disponibles",systemImage:"bell.slash").font(.subheadline)
                Sub("Podés consultar y marcar los avisos sincronizados mientras la app está abierta.")
                #else
                HStack {
                    Label(store.pushRegistered ? "Avisos del teléfono activos":"Recibí alertas aunque no tengas abierta la app",systemImage:"bell.badge").font(.subheadline)
                    Spacer()
                    if !store.pushRegistered { Button(store.pushBusy ? "Activando…":"Activar") { Task { await store.push(ask:true) } }.buttonStyle(.bordered).disabled(store.pushBusy) }
                }
                if let error = store.pushError { Text(error).foregroundColor(.red).font(.caption) }
                #endif
            }
            if store.noticeLoading { ProgressView() }
            if let error = store.noticeError { ErrorBox(message:error,retry:{ Task { await store.loadNotices(force:true) } }) }
            if store.notices.isEmpty && store.noticesLoaded { EmptyBox(message:"No hay notificaciones. Los avisos de tu negocio aparecerán acá.",icon:"bell") }
            ForEach(Array(store.notices.enumerated()),id:\.offset) { _,n in
                let unread = !n.present("readAt")
                Button {
                    if unread { Task { await store.mark(n.integer("id")) } }
                } label: {
                    Card {
                        HStack(alignment:.top) {
                            Image(systemName:noticeIcon(n.string("kind"))).foregroundColor(.gastroTeal).padding(10).background(Color.gastroMint.opacity(0.12)).clipShape(Circle())
                            VStack(alignment:.leading,spacing:6) {
                                Text(n.string("title","Aviso")).fontWeight(unread ? .bold:.medium).foregroundColor(.gastroNavy)
                                Text(n.string("message")).font(.subheadline).multilineTextAlignment(.leading).foregroundColor(.gastroNavy)
                                Sub(AR.time(n.string("createdAt")))
                            }
                            Spacer(minLength:0)
                            if unread { Circle().fill(Color.gastroTeal).frame(width:8,height:8).accessibilityLabel("Sin leer") }
                        }
                    }
                }.buttonStyle(.plain)
            }
            if store.noticeBefore != nil {
                Button("Cargar más") { Task { await store.loadNotices(append:true) } }.buttonStyle(.bordered).disabled(store.noticeLoading)
            }
        }
    }
}
