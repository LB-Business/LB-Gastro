import SwiftUI

enum OwnerTab: String, CaseIterable { case general, sales, orders, notices, stock }
@MainActor final class OwnerStore: ObservableObject {
    let account: Account, token: String
    var api: OwnerAPI { account.api }
    @Published var tab: OwnerTab = .general
    @Published private(set) var data: JSON?
    @Published var business = "Administración"
    @Published var period = Period.today
    @Published var anchor: Date? = nil
    @Published var serverDay: Date? = nil
    @Published var filters = OrderFilters()
    @Published private(set) var checked: Date? = nil
    @Published private(set) var error: String? = nil
    @Published private(set) var loading = false
    @Published private(set) var nextCursor: String? = nil
    @Published private(set) var moreLoading = false
    @Published private(set) var paged = false
    @Published private(set) var notices: [JSON] = []
    @Published private(set) var unread = 0
    @Published private(set) var noticeBefore: Int64? = nil
    @Published private(set) var noticeLoading = false
    @Published private(set) var noticeError: String? = nil
    @Published private(set) var noticesLoaded = false
    @Published private(set) var pushRegistered = false
    @Published private(set) var pushBusy = false
    @Published private(set) var pushError: String? = nil
    private var etag: String?, generation = 0, noticesPaged = false
    private var noticeNeedsRefresh = false
    var foreground = true
    var active: Bool { account.token == token }
    var today: Date { serverDay ?? AR.today }
    var selected: Date { anchor ?? today }
    init(account: Account, token: String) { self.account = account; self.token = token }
    func fail(_ e: Error) async -> String {
        if let x = e as? APIError {
            if x.status == 401 { await account.expire(token) }
            return x.status == 404 ? "Actualizá el servidor de LB Gastro para habilitar esta consulta." : x.message
        }
        return e.localizedDescription
    }
    func reset() {
        generation += 1; data = nil; etag = nil; checked = nil; error = nil; loading = false
        nextCursor = nil; moreLoading = false; paged = false
    }
    func select(_ value: OwnerTab) {
        guard tab != value else { return }; tab = value; reset()
        Task { await load() }
    }
    func sales(_ p: Period) {
        tab = .sales; period = p; anchor = nil; reset(); Task { await load() }
    }
    func choosePeriod(_ p: Period) {
        period = p
        if let a = anchor, p.start(a) == p.start(today) { anchor = nil }
        reset(); Task { await load() }
    }
    func chooseDate(_ d: Date) {
        anchor = period.start(d) == period.start(today) ? nil : d
        reset(); Task { await load() }
    }
    func apply(_ value: OrderFilters) { filters = value; reset(); Task { await load() } }
    func load(force: Bool = false) async {
        guard active, foreground else { return }
        if tab == .notices { await loadNotices(force:force); return }
        guard !loading, !moreLoading, tab != .orders || !paged || force else { return }
        let g = generation, requested = tab; loading = true
        defer { if generation == g { loading = false } }
        var query: [String:String] = [:], path = ""
        switch requested {
        case .general: path = "overview"
        case .sales:
            path = "report"; query = ["period":period.rawValue,"summaryOnly":"1"]
            if let a = anchor { query["anchor"] = AR.day(a) }
        case .orders: path = "orders"; query = filters.query
        case .stock: path = "stock"
        case .notices: return
        }
        do {
            let r = try await api.json(path,token:token,query:query,etag:force || (requested != .general && requested != .sales) ? nil : etag)
            guard active, generation == g else { return }
            if let d = r.data {
                data = d; business = d.string("business",business)
                if let day = AR.parseDay(d.string("serverDay")) { serverDay = day }
                if requested == .orders { nextCursor = d["nextCursor"] as? String; paged = false }
            }
            etag = r.etag; checked = Date(); error = nil
        } catch {
            let msg = await fail(error)
            if active, generation == g { self.error = msg }
        }
    }
    func moreOrders() async {
        guard active, tab == .orders, !loading, !moreLoading, let cursor = nextCursor else { return }
        let g = generation; moreLoading = true
        defer { if generation == g { moreLoading = false } }
        do {
            var q = filters.query; q["cursor"] = cursor
            let r = try await api.json("orders",token:token,query:q)
            guard active, generation == g, let incoming = r.data, var d = data else { return }
            let old = d.rows("orders"); var keys = Set(old.map(orderKey))
            d["orders"] = old + incoming.rows("orders").filter { keys.insert(orderKey($0)).inserted }
            data = d; nextCursor = incoming["nextCursor"] as? String; paged = true; error = nil
        } catch { let msg = await fail(error); if active, generation == g { self.error = msg } }
    }
    func loadNotices(append: Bool = false, force: Bool = false) async {
        guard active, foreground, !noticeLoading, !append || noticeBefore != nil else { return }
        noticeLoading = true
        defer {
            noticeLoading = false
            if noticeNeedsRefresh { noticeNeedsRefresh = false; Task { await loadNotices() } }
        }
        do {
            let query = append ? ["before":String(noticeBefore!)] : [:]
            let r = try await api.json("notifications",token:token,query:query)
            guard active, let d = r.data else { return }
            let items = d.rows("items"); unread = Int(d.integer("unread")); business = d.string("business",business)
            if append {
                var ids = Set(notices.map { $0.integer("id") })
                notices += items.filter { ids.insert($0.integer("id")).inserted }; noticesPaged = true
            } else if noticesPaged && !force {
                var fresh: [Int64:JSON] = [:]; for item in items { fresh[item.integer("id")] = item }
                let ids = Set(notices.map { $0.integer("id") })
                notices = items.filter { !ids.contains($0.integer("id")) } + notices.map { fresh[$0.integer("id")] ?? $0 }
            } else { notices = items; noticesPaged = false }
            if append || !noticesPaged { noticeBefore = (d["nextBefore"] as? NSNumber)?.int64Value }
            noticesLoaded = true; noticeError = nil
        } catch { let msg = await fail(error); if active { noticeError = msg } }
    }
    func mark(_ id: Int64? = nil) async {
        guard active, let through = notices.first?.integer("id") else { return }
        do {
            let payload: JSON
            if let id = id { payload = ["id":id] } else { payload = ["all":true,"through":through] }
            _ = try await api.json("notifications/read",method:"POST",token:token,payload:payload)
            guard active else { return }
            let now = ISO8601DateFormatter().string(from:Date())
            var removed = 0
            notices = notices.map { n in
                guard !n.present("readAt"), id == n.integer("id") || (id == nil && n.integer("id") <= through) else { return n }
                var m = n; m["readAt"] = now; removed += 1; return m
            }
            unread = max(0,unread-removed)
            if noticeLoading { noticeNeedsRefresh = true } else { await loadNotices(force:id == nil) }
        } catch { let msg = await fail(error); if active { noticeError = msg } }
    }
    func push(ask: Bool = false) async {
        guard active, foreground, !pushBusy else { return }; pushBusy = true
        defer { pushBusy = false }
        do {
            if let fcm = try await PushBridge.shared.registration(ask:ask), active {
                _ = try await api.json("push/register",method:"POST",token:token,payload:["token":fcm])
                if active { pushRegistered = true; pushError = nil }
            } else if active { pushRegistered = false; pushError = PushBridge.shared.lastError }
        } catch { let msg = await fail(error); if active { pushRegistered = false; pushError = msg } }
    }
    func poll() async {
        guard active, foreground else { return }
        if tab == .notices { await loadNotices() }
        else { async let a: Void = load(); async let b: Void = loadNotices(); _ = await (a,b) }
        if !pushRegistered { await push() }
    }
}
