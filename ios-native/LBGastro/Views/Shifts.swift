import SwiftUI
import Combine

@MainActor struct UnitsView: View {
    let items: [ProductUnits]?
    var body: some View {
        VStack(alignment:.leading,spacing:7) {
            Divider(); Text("Unidades vendidas").font(.subheadline.bold()).foregroundColor(.gastroNavy)
            if let items = items {
                if items.isEmpty { Sub("Sin productos vendidos.") }
                let categories = items.reduce(into:[String]()) { a,p in if !a.contains(p.category) { a.append(p.category) } }
                ForEach(categories,id:\.self) { category in
                    let group = items.filter { $0.category == category }
                    HStack {
                        Text(category.isEmpty ? "Otros":category).font(.subheadline.bold())
                        Spacer(); Text("\(group.reduce(Int64(0)) { $0 + $1.units }) u.").font(.subheadline.bold())
                    }.foregroundColor(.gastroTeal)
                    ForEach(group) { p in
                        HStack { Text(p.name).font(.subheadline); Spacer(); Text("\(p.units) u.").font(.subheadline.weight(.semibold)) }
                    }
                }
            } else { Sub("Pendiente de conciliar el detalle de ventas del turno. Actualizá cuando la caja termine de sincronizar.") }
        }
    }
}
@MainActor struct ShiftCard: View {
    let s: JSON
    var body: some View {
        let isClosed = closed(s)
        let overdue = !isClosed && (s.number("windowEnd").map { Date().timeIntervalSince1970*1000 >= $0 } ?? false)
        let diff = s.integer("countedCents") - expected(s)
        Card {
            HStack(alignment:.top) {
                Text(s.string("name","Turno") + " · " + AR.shiftTime(s.number("windowStart")) + "–" + AR.shiftTime(s.number("windowEnd"))).font(.headline)
                Spacer(); Text(isClosed ? "CERRADO":overdue ? "PENDIENTE":"ABIERTO").font(.caption.bold()).foregroundColor(overdue ? .red:.gastroTeal)
            }
            Sub("Responsable: " + s.string("responsible","Caja")); Sub("Equipo: " + s.string("deviceId","—"))
            Sub("Apertura " + AR.shiftTime(s.number("openedAt"),full:true) + (isClosed ? " · Cierre " + AR.shiftTime(s.number("closedAt"),full:true):""))
            Divider()
            Sub("Ventas del turno"); Text(AR.money(revenue(s))).font(.title.bold()).foregroundColor(.gastroNavy)
            Sub("\(s.integer("paidCount")) pedidos · \(s.integer("voidedCount")) anulados")
            Amount(label:"Efectivo",cents:s.integer("cashCents")); Amount(label:"Tarjeta",cents:s.integer("cardCents")); Amount(label:"Transferencia / QR",cents:s.integer("transferCents"))
            Divider()
            Amount(label:"Fondo inicial",cents:s.integer("openingCents")); Amount(label:"Ingresos de caja",cents:s.integer("cashInCents")); Amount(label:"Retiros de caja",cents:s.integer("cashOutCents"))
            Amount(label:"Efectivo esperado",cents:expected(s))
            if isClosed {
                Amount(label:"Efectivo contado",cents:s.integer("countedCents"))
                Amount(label: diff < 0 ? "Faltante de caja" : diff > 0 ? "Sobrante de caja":"Caja cuadrada",cents:abs(diff),color:diff < 0 ? .red : diff > 0 ? .orange:.gastroTeal)
                if !s.string("closingNote").isEmpty { Sub("Observación: " + s.string("closingNote")) }
            } else { Sub("Arqueo pendiente. El efectivo contado se registra al cerrar el turno.") }
            UnitsView(items:summarizeProducts([s]))
            Sub("Recibido: " + AR.time(s.string("receivedAt")))
        }
    }
}
@MainActor struct ShiftBreakdown: View {
    @ObservedObject var store: OwnerStore
    let from: String, to: String
    @State private var groups: [ShiftGroup]? = nil
    @State private var error: String? = nil
    @State private var loading = false
    @State private var completed = 0
    @State private var total = 0
    @State private var checked: Date? = nil
    @State private var selected: ShiftGroup?
    @State private var request = UUID()
    var body: some View {
        Card {
            HStack {
                Heading("Ventas por turnos"); Spacer()
                Button { Task { await load() } } label: { Image(systemName:"arrow.clockwise") }.disabled(loading).accessibilityLabel("Actualizar turnos")
            }
            Sub("Según el día de inicio de cada turno. Un turno nocturno puede incluir ventas del día siguiente.")
            if loading {
                ProgressView(value:Double(completed),total:Double(max(1,total))).tint(.gastroTeal)
                Sub("Consultando turnos: \(completed) de \(total) días")
            }
            if let error = error {
                Text(error).font(.caption).foregroundColor(.red)
                if groups != nil { Sub("Se muestra la última consulta completa.") }
                Button("Reintentar turnos") { Task { await load() } }.disabled(loading)
            }
            if let checked = checked { Sub("Actualizado: " + AR.format(checked,"HH:mm")) }
            if let groups = groups {
                if groups.isEmpty { Sub("No hay turnos sincronizados en este período.") }
                else {
                    Sub("Total de turnos sincronizados")
                    Text(AR.money(groups.reduce(Int64(0)) { $0 + $1.sales })).font(.title.bold()).foregroundColor(.gastroNavy)
                    ForEach(groups) { group in
                        VStack(alignment:.leading,spacing:10) {
                            HStack {
                                Text(group.title).font(.headline).foregroundColor(.gastroNavy); Spacer()
                                Button("Ver detalle") { selected = group }.font(.caption.bold())
                            }
                            Text(AR.money(group.sales)).font(.title2.bold())
                            Sub("\(group.sum("paidCount")) pedidos · \(group.sum("voidedCount")) anulados")
                            Sub("\(group.closedCount) cerrados · \(group.sessions.count-group.closedCount) sin cierre")
                            Amount(label:"Efectivo",cents:group.sum("cashCents")); Amount(label:"Tarjeta",cents:group.sum("cardCents")); Amount(label:"Transferencia / QR",cents:group.sum("transferCents"))
                            if group.closedCount > 0 {
                                Amount(label:"Faltantes en cierres",cents:group.shortage,color:.red)
                                Amount(label:"Sobrantes en cierres",cents:group.surplus,color:.orange)
                            }
                            UnitsView(items:summarizeProducts(group.sessions))
                        }.padding(12).background(Color.gastroPaper).cornerRadius(14)
                    }
                    Sub("Los importes y unidades corresponden a los resúmenes conciliados de caja. Pueden diferir de las ventas por fecha debido a turnos nocturnos, ventas sin turno, anulaciones posteriores al cierre o sincronización pendiente.")
                }
            }
        }.task { await load() }
            .onDisappear { request = UUID(); loading = false }
            .sheet(item:$selected) { group in
                ScrollView { VStack(spacing:12) {
                    SheetHeader(title:group.title)
                    ForEach(Array(group.sessions.sorted { $0.integer("windowStart") > $1.integer("windowStart") }.enumerated()),id:\.offset) { _,s in
                        ShiftCard(s:s)
                    }
                }.padding() }.background(Color.gastroPaper)
            }
    }
    private func load() async {
        guard !loading, store.active else { return }
        let id = UUID(); request = id; loading = true; completed = 0; total = 0; error = nil
        defer { if request == id { loading = false } }
        do {
            guard let begin = AR.parseDay(from), let end = AR.parseDay(to),
                  let days = AR.calendar.dateComponents([.day],from:begin,to:end).day, (0...30).contains(days) else { throw DomainError.invalid }
            total = days+1
            var all: [JSON] = []
            // Sequential requests avoid overloading the existing VPS.
            for i in 0...days {
                if request != id || Task.isCancelled || !store.active { return }
                let day = AR.calendar.date(byAdding:.day,value:i,to:begin)!
                let r = try await store.api.shifts(store.token,day:AR.day(day))
                if request != id || Task.isCancelled || !store.active { return }
                if r.flag("truncated") { throw DomainError.truncated }
                guard let items = r["items"] as? [JSON] else { throw DomainError.invalid }
                all.append(contentsOf:items); completed += 1
            }
            if request == id { groups = try groupShifts(all); checked = Date() }
        } catch {
            let message = await store.fail(error)
            if request == id && !Task.isCancelled && store.active { self.error = message }
        }
    }
}

@MainActor struct CashShiftsView: View {
    @ObservedObject var store: OwnerStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var anchor: Date? = nil
    @State private var data: JSON? = nil
    @State private var error: String? = nil
    @State private var busy = false
    @State private var generation = 0
    var day: Date { anchor ?? store.today }
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    HStack {
                        Button { choose(AR.calendar.date(byAdding:.day,value:-1,to:day)!) } label: { Image(systemName:"chevron.left").padding(8) }.disabled(day <= AR.earliest)
                        Spacer()
                        DatePicker("Día",selection:Binding(get:{day},set:{choose($0)}),in:AR.earliest...store.today,displayedComponents:.date).labelsHidden()
                        Spacer()
                        Button { choose(AR.calendar.date(byAdding:.day,value:1,to:day)!) } label: { Image(systemName:"chevron.right").padding(8) }.disabled(day >= store.today)
                    }.environment(\.calendar,AR.calendar).environment(\.timeZone,AR.zone)
                    Sub("Cajas independientes · según el día de inicio del turno. Los cierres no se reescriben por anulaciones posteriores.")
                    if busy { ProgressView() }
                    if let error = error { ErrorBox(message:error,retry:{ Task { await load() } }) }
                    if let data = data {
                        Heading(data.string("business",store.business))
                        if data.rows("items").isEmpty { EmptyBox(message:"Todavía no hay turnos sincronizados para este día.",icon:"clock") }
                        ForEach(Array(data.rows("items").enumerated()),id:\.offset) { _,s in ShiftCard(s:s) }
                        if data.flag("truncated") { Sub("Se muestran hasta 100 turnos de este día. Contactá a soporte para el histórico completo.") }
                    }
                }.padding()
            }.background(Color.gastroPaper).refreshable { await load() }
            .navigationTitle("Turnos de caja").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItem(placement:.primaryAction) { Button { Task { await load() } } label: { Image(systemName:"arrow.clockwise") }.disabled(busy) }
            }
        }.navigationViewStyle(.stack)
        .task {
            await load()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds:15_000_000_000)
                if Task.isCancelled { break }
                if phase == .active && anchor == nil { await load() }
            }
        }.onChange(of:phase) { p in if p == .active { Task { await load() } } }
    }
    private func choose(_ date: Date) { generation += 1; busy = false; anchor = AR.day(date) == AR.day(store.today) ? nil:date; data = nil; error = nil; Task { await load() } }
    private func load() async {
        guard !busy, store.active, phase == .active else { return }
        let g = generation; busy = true
        defer { if generation == g { busy = false } }
        do {
            let d = try await store.api.shifts(store.token,day:AR.day(day))
            if generation == g, store.active { data = d; error = nil; if let serverDay = AR.parseDay(d.string("serverDay")) { store.serverDay = serverDay } }
        } catch { let msg = await store.fail(error); if generation == g, store.active { self.error = msg } }
    }
}
