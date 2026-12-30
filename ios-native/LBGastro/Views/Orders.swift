import SwiftUI
import Combine

@MainActor struct OrderFiltersView: View {
    @ObservedObject var store: OwnerStore
    @Environment(\.dismiss) private var dismiss
    @State var draft: OrderFilters
    var body: some View {
        NavigationView {
            Form {
                Section("Período") {
                    Picker("Período",selection:$draft.period) {
                        ForEach(OrderFilters.periods,id:\.0) { p in Text(p.1).tag(p.0) }
                    }
                    if ["today","week","month"].contains(draft.period) { DatePicker("Fecha",selection:$draft.anchor,in:AR.earliest...store.today,displayedComponents:.date) }
                    if draft.period == "custom" {
                        DatePicker("Desde",selection:$draft.from,in:AR.earliest...store.today,displayedComponents:.date)
                        DatePicker("Hasta",selection:$draft.to,in:AR.earliest...store.today,displayedComponents:.date)
                    }
                }
                Section("Pedido") {
                    TextField("Número (opcional)",text:$draft.number).keyboardType(.numberPad)
                    Picker("Medio de pago",selection:$draft.payment) { Text("Todos").tag(""); ForEach(["Efectivo","Transferencia","Tarjeta"],id:\.self) { Text($0).tag($0) } }
                    Picker("Estado",selection:$draft.status) { Text("Todos").tag(""); Text("Cobrados").tag("paid"); Text("Anulados").tag("voided") }
                }
                if !draft.valid { Text("Ingresá un número válido y un rango de fechas correcto.").foregroundColor(.red).font(.caption) }
                Section { PrimaryButton(title:"Aplicar filtros") { guard draft.valid else { return }; store.apply(draft); dismiss() }.disabled(!draft.valid) }
            }.navigationTitle("Filtrar pedidos").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cancelar") { dismiss() } } }
        }.environment(\.calendar,AR.calendar).environment(\.timeZone,AR.zone)
    }
}
struct TicketSelection: Identifiable { let order: JSON; var id: String { orderKey(order) } }
@MainActor struct OrdersView: View {
    @ObservedObject var store: OwnerStore; let d: JSON
    @State private var selected: TicketSelection?
    var body: some View {
        let rows = d.rows("orders")
        VStack(alignment:.leading,spacing:12) {
            Heading("Pedidos")
            Sub("\(rows.count) pedidos cargados" + (store.paged ? " · actualizá para ver los últimos":""))
            if rows.isEmpty { EmptyBox(message:"Todavía no hay pedidos recibidos en este período.",icon:"doc.text") }
            ForEach(Array(rows.enumerated()),id:\.offset) { _,o in
                Button { selected = TicketSelection(order:o) } label: {
                    Card {
                        HStack {
                            Text("#"+AR.orderNumber(o.integer("number"))).font(.subheadline.bold()).foregroundColor(.gastroTeal).padding(10).background(Color.gastroMint.opacity(0.12)).cornerRadius(10)
                            VStack(alignment:.leading,spacing:4) {
                                Text(AR.time(o.string("createdAt"))).font(.subheadline.bold()).foregroundColor(.gastroNavy)
                                Text(o.string("payment","No registrado") + (o.string("status") == "voided" ? " · ANULADO":"")).font(.caption).foregroundColor(o.string("status") == "voided" ? .red:.gastroMuted)
                            }
                            Spacer(minLength:5)
                            Text(AR.money(o.integer("totalCents"))).bold().foregroundColor(.gastroNavy).lineLimit(1).minimumScaleFactor(0.55)
                            Image(systemName:"chevron.right").foregroundColor(.gastroMuted).font(.caption)
                        }
                    }
                }.buttonStyle(.plain)
            }
            if store.nextCursor != nil {
                PrimaryButton(title:"Cargar 50 pedidos más",busy:store.moreLoading) { Task { await store.moreOrders() } }.disabled(store.loading)
            }
        }.sheet(item:$selected) { TicketView(business:store.business,o:$0.order) }
    }
}
@MainActor struct TicketView: View {
    let business: String, o: JSON
    var body: some View {
        ScrollView {
            VStack(spacing:14) {
                SheetHeader(title:"Ticket del pedido")
                VStack(alignment:.leading,spacing:11) {
                    VStack(spacing:6) {
                        Text(business.uppercased()).font(.title2.bold())
                        Text("TICKET INTERNO")
                        Text("PEDIDO " + AR.orderNumber(o.integer("number"))).font(.title.bold())
                        Text(o.present("createdAt") ? AR.time(o.string("createdAt")) : o.string("day","Fecha no disponible"))
                        if o.string("status") == "voided" {
                            Text("ANULADO").font(.headline.bold()).foregroundColor(.red)
                            if !o.string("voidReason").isEmpty { Text("Motivo: " + o.string("voidReason")).foregroundColor(.red) }
                        }
                    }.frame(maxWidth:.infinity)
                    Divider()
                    if o.rows("lines").isEmpty { Text("Detalle de productos no disponible.") }
                    ForEach(Array(o.rows("lines").enumerated()),id:\.offset) { _,line in
                        Text("\(AR.quantity(line.number("quantity") ?? 0)) × \(line.string("name"))").bold()
                        if !line.string("notes").isEmpty { Text("› " + line.string("notes")).padding(.leading,10) }
                        HStack { Text(AR.money(line.integer("unitPriceCents"))+" c/u"); Spacer(); Text(AR.money(line.integer("totalCents"))) }
                    }
                    Divider()
                    HStack { Text(o.string("status") == "voided" ? "TOTAL ORIGINAL":"TOTAL").bold(); Spacer(); Text(AR.money(o.integer("totalCents"))).font(.title2.bold()) }
                    Text("Pago: "+o.string("payment","No registrado"))
                    if !o.string("createdBy").isEmpty { Text("Caja: "+o.string("createdBy")) }
                    if o.integer("revision") > 2 { Text("Revisión: \(o.integer("revision"))") }
                    Text("NO VÁLIDO COMO FACTURA").bold().frame(maxWidth:.infinity).padding(.top)
                }.font(.system(.subheadline,design:.monospaced)).foregroundColor(.black).padding(20).background(.white).border(Color.gastroMuted.opacity(0.2))
                Sub("Copia digital del pedido sincronizado.")
            }.padding()
        }.background(Color.gastroPaper).preferredColorScheme(.light)
    }
}
