import SwiftUI
import Combine

@MainActor struct RevenueHero: View {
    let label: String, d: JSON
    var body: some View {
        let c = d.object("comparison")
        VStack(alignment:.leading,spacing:10) {
            Label(label,systemImage:"banknote").font(.subheadline).foregroundColor(.white.opacity(0.85))
            Text(AR.money(d.integer("revenueCents"))).font(.system(size:40,weight:.heavy,design:.rounded)).lineLimit(1).minimumScaleFactor(0.5)
            Text("\(d.integer("orderCount")) pedidos cobrados · excluye anulados").font(.caption).foregroundColor(.white.opacity(0.8))
            if !c.isEmpty {
                if let pct = c.number("revenueDeltaPct") {
                    Label((pct >= 0 ? "+" : "") + AR.quantity(pct) + "%",systemImage:pct >= 0 ? "chart.line.uptrend.xyaxis":"chart.line.downtrend.xyaxis")
                        .font(.subheadline.bold()).foregroundColor(pct >= 0 ? .mint : Color(red:1,green:0.65,blue:0.65))
                } else { Text("Sin base para comparar").font(.caption) }
                Text("Anterior: " + AR.money(c.integer("revenueCents"))).font(.subheadline.bold())
                Text("Comparación: \(c.string("from")) – \(c.string("to"))" + (c.flag("currentPartial") ? " · hoy parcial":"")).font(.caption).foregroundColor(.white.opacity(0.75))
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(22).foregroundColor(.white).background(Color.gastroNavy).cornerRadius(24)
    }
}
@MainActor struct Projection: View {
    let p: JSON
    var body: some View {
        Card {
            Label("Proyección de cierre de mes",systemImage:"chart.line.uptrend.xyaxis").font(.headline).foregroundColor(.gastroNavy)
            if let estimate = p.number("estimateCents") {
                Text(AR.money(Int64(estimate))).font(.largeTitle.bold()).foregroundColor(.gastroNavy).lineLimit(1).minimumScaleFactor(0.5)
                Text("Estimación, no venta confirmada").font(.caption.bold()).foregroundColor(.gastroTeal)
                Amount(label:"Ya vendido",cents:p.integer("actualCents"))
                ProgressView(value:estimate > 0 ? min(1,max(0,Double(p.integer("actualCents"))/estimate)):0).tint(.gastroMint)
                Amount(label:"Promedio diario observado",cents:p.integer("averageCents"))
                HStack { Sub("Días restantes"); Spacer(); Text("\(p.integer("remainingDays"))").bold() }
                Divider()
                Sub("Ventas acumuladas + promedio de \(p.integer("observedDays")) días completos × días restantes. Incluye días sin ventas; no estima lo que falta vender hoy. Depende de los datos sincronizados.")
            } else { Heading("Datos insuficientes"); Sub("La estimación estará disponible cuando haya al menos un día calendario completo con historial registrado.") }
        }
    }
}
@MainActor struct SalesChart: View {
    let title: String, points: [JSON]
    var hourly = false; var bestDay: JSON = [:]
    @State private var selected: Int?
    private func label(_ p: JSON) -> String {
        hourly ? String(format:"%02lld h",p.integer("hour")) : AR.parseDay(p.string("day")).map { AR.format($0,"d MMM") } ?? p.string("day")
    }
    var body: some View {
        Card {
            Heading(title)
            if !bestDay.isEmpty { Sub("Mejor día: \(label(bestDay)) · \(AR.money(bestDay.integer("revenueCents")))") }
            let peak = points.map { $0.integer("revenueCents") }.max() ?? 0
            if peak <= 0 { Sub("Sin ventas en este período.") }
            else {
                Amount(label:"Máximo",cents:peak)
                HStack(alignment:.bottom,spacing:3) {
                    ForEach(points.indices,id:\.self) { i in
                        let p = points[i], amount = p.integer("revenueCents")
                        Button { selected = i } label: {
                            RoundedRectangle(cornerRadius:3).fill(selected == i || amount == peak ? Color.gastroTeal : Color.gastroMint.opacity(0.52))
                                .frame(height:max(2,116 * CGFloat(max(0,amount))/CGFloat(peak))).frame(maxWidth:.infinity)
                                .frame(height:116,alignment:.bottom)
                        }.buttonStyle(.plain).accessibilityLabel("\(label(p)) · \(AR.money(amount)) · \(p.integer("orderCount")) pedidos")
                    }
                }
                HStack {
                    if let first = points.first { Sub(label(first)) }; Spacer()
                    if points.count > 2 { Sub(label(points[points.count/2])); Spacer() }
                    if let last = points.last { Sub(label(last)) }
                }
                if let i = selected, points.indices.contains(i) { let p = points[i]; Sub("\(label(p)) · \(AR.money(p.integer("revenueCents"))) · \(p.integer("orderCount")) pedidos") }
                else { Sub("Tocá una barra para consultar su importe y pedidos.") }
            }
        }
    }
}
@MainActor struct Payments: View {
    let d: JSON, total: Int64
    var body: some View {
        Card {
            Heading("Medios de pago")
            ForEach(["Efectivo","Transferencia","Tarjeta"],id:\.self) { method in
                let amount = d.rows("methods").filter { $0.string("name") == method }.reduce(Int64(0)) { $0 + $1.integer("amountCents") }
                Amount(label:method,cents:amount)
                ProgressView(value:total > 0 ? min(1,max(0,Double(amount)/Double(total))):0).tint(.gastroTeal)
            }
        }
    }
}
@MainActor struct Products: View {
    let rows: [JSON]; var limit = 15
    var body: some View {
        Card {
            Heading("Productos más vendidos")
            if rows.isEmpty { Sub("Todavía no hay ventas.") }
            ForEach(Array(rows.prefix(limit).enumerated()),id:\.offset) { _, p in
                HStack {
                    VStack(alignment:.leading,spacing:4) { Text(p.string("name","Producto")).fontWeight(.semibold); Sub(AR.money(p.integer("revenueCents"))) }
                    Spacer(); Text("\(p.integer("units")) u.").font(.subheadline.bold()).foregroundColor(.gastroTeal).padding(8).background(Color.gastroMint.opacity(0.1)).cornerRadius(9)
                }
                Divider()
            }
        }
    }
}
@MainActor struct OverviewView: View {
    @ObservedObject var store: OwnerStore
    let d: JSON; var openShifts: () -> Void
    var body: some View {
        let month = d.object("month"), week = d.object("week"), day = d.object("today")
        VStack(alignment:.leading,spacing:12) {
            Heading("Resumen general")
            Button(action:openShifts) { Label("Resumen por turnos de caja",systemImage:"clock").frame(maxWidth:.infinity) }.buttonStyle(.bordered)
            RevenueHero(label:"Ventas de " + AR.format(AR.parseDay(month.string("from")) ?? store.today,"MMMM"),d:month)
            Projection(p:d.object("projection"))
            HStack {
                Button { store.sales(.today) } label: { Metric(label:"Ventas de hoy",value:AR.money(day.integer("revenueCents")),icon:"calendar") }.buttonStyle(.plain)
                Button { store.sales(.week) } label: { Metric(label:"Esta semana",value:AR.money(week.integer("revenueCents")),icon:"calendar.badge.clock") }.buttonStyle(.plain)
            }
            HStack {
                Button { store.sales(.month) } label: { Metric(label:"Pedidos del mes",value:String(month.integer("orderCount")),icon:"doc.text") }.buttonStyle(.plain)
                Button { store.sales(.month) } label: { Metric(label:"Ticket promedio",value:AR.money(month.integer("averageCents")),icon:"chart.bar") }.buttonStyle(.plain)
            }
            SalesChart(title:"Evolución de ventas del mes",points:d.rows("daily"),bestDay:d.object("bestDay"))
            Payments(d:d,total:month.integer("revenueCents")); Products(rows:d.rows("products"),limit:5)
        }
    }
}
@MainActor struct ReportView: View {
    @ObservedObject var store: OwnerStore
    let d: JSON
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            RevenueHero(label:"Ventas registradas",d:d)
            if let from = d["from"] as? String, let to = d["to"] as? String {
                ShiftBreakdown(store:store,from:from,to:to).id(from+":"+to)
            }
            HStack { Metric(label:"Pedidos",value:String(d.integer("orderCount")),icon:"doc.text"); Metric(label:"Ticket promedio",value:AR.money(d.integer("averageCents")),icon:"chart.bar") }
            HStack { Metric(label:"Unidades",value:String(d.integer("units")),icon:"bag"); Metric(label:"Anulados",value:String(d.integer("voidedCount")),icon:"xmark.circle") }
            SalesChart(title:store.period == .today ? "Ventas por hora":"Ventas por día",points:d.rows(store.period == .today ? "hourly":"daily"),hourly:store.period == .today)
            Payments(d:d,total:d.integer("revenueCents")); Products(rows:d.rows("products"))
        }
    }
}
@MainActor struct DateControls: View {
    @ObservedObject var store: OwnerStore
    var body: some View {
        VStack(spacing:10) {
            Picker("Período",selection:Binding(get:{store.period},set:{store.choosePeriod($0)})) {
                ForEach(Period.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            Card {
                HStack {
                    Button { store.chooseDate(store.period.move(store.selected,-1)) } label: { Image(systemName:"chevron.left").padding(6) }.disabled(store.period.move(store.selected,-1) < AR.earliest).accessibilityLabel("Período anterior")
                    Spacer()
                    VStack(spacing:5) {
                        Text(store.period.label(store.selected)).font(.headline).foregroundColor(.gastroNavy).multilineTextAlignment(.center)
                        DatePicker("Elegir fecha",selection:Binding(get:{store.selected},set:{store.chooseDate($0)}),in:AR.earliest...max(store.today,AR.earliest),displayedComponents:.date).labelsHidden()
                    }
                    Spacer()
                    Button { store.chooseDate(store.period.move(store.selected,1)) } label: { Image(systemName:"chevron.right").padding(6) }.disabled(store.period.start(store.selected) >= store.period.start(store.today)).accessibilityLabel("Período siguiente")
                }
                if store.anchor != nil { Button("Volver al período actual") { store.chooseDate(store.today) }.font(.caption) }
            }
        }.environment(\.timeZone,AR.zone).environment(\.calendar,AR.calendar)
    }
}
