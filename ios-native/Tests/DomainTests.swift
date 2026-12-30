import XCTest
@testable import LBGastro

final class DomainTests: XCTestCase {
    func testArgentina() {
        XCTAssertEqual(AR.money(400000),"$ 4.000")
        XCTAssertEqual(AR.money(123456),"$ 1.234,56")
        XCTAssertEqual(AR.time("2026-12-17T12:30:00Z"),"17/12 · 09:30")
        XCTAssertEqual(AR.orderNumber(108),"108")
        XCTAssertEqual(AR.orderNumber(1),"001")
        let date = AR.parseDay("2026-12-16")!
        XCTAssertEqual(AR.day(Period.week.start(date)),"2026-12-14")
        XCTAssertEqual(AR.day(Period.week.end(date)),"2026-12-20")
        XCTAssertEqual(AR.day(Period.month.end(AR.parseDay("2024-02-08")!)),"2024-02-29")
    }
    func testFilters() {
        var f = OrderFilters()
        XCTAssertEqual(f.query,["period":"all"])
        f.period = "custom"; f.from = AR.parseDay("2026-12-01")!; f.to = AR.parseDay("2026-12-10")!
        f.number = "001"; f.payment = "Efectivo"; f.status = "voided"
        XCTAssertTrue(f.valid)
        XCTAssertEqual(f.query,["period":"custom","from":"2026-12-01","to":"2026-12-10","number":"001","payment":"Efectivo","status":"voided"])
        f.number = "0"; XCTAssertFalse(f.valid)
    }
    func testShiftRevenueAndDifferences() throws {
        let start = AR.parseDay("2026-12-15")!.timeIntervalSince1970*1000
        let a: JSON = ["name":"Mañana","windowStart":start,"windowEnd":start+28_800_000,"openingCents":1000,"cashCents":2000,"cardCents":3000,"transferCents":4000,"cashInCents":500,"cashOutCents":300,"countedCents":3100,"closedAt":start+1000,"products":[["category":"Panchos","name":"Clásico","units":2]]]
        var b = a; b["windowStart"] = start+86_400_000; b["windowEnd"] = start+86_400_000+28_800_000; b["countedCents"] = 3400
        XCTAssertEqual(expected(a),3200)
        XCTAssertEqual(revenue(a),9000)
        let groups = try groupShifts([a,b])
        XCTAssertEqual(groups.count,1); XCTAssertEqual(groups[0].sales,18000)
        XCTAssertEqual(groups[0].shortage,100); XCTAssertEqual(groups[0].surplus,200)
        XCTAssertEqual(summarizeProducts([a,b])?.first?.units,4)
        b.removeValue(forKey:"products"); XCTAssertNil(summarizeProducts([a,b]))
        XCTAssertThrowsError(try groupShifts([["windowStart":1,"windowEnd":0]]))
    }
    func testInventoryUnknownVsZero() {
        let unknown: JSON = ["quantity":NSNull()]
        let zero: JSON = ["quantity":0]
        XCTAssertNil(unknown.number("quantity")); XCTAssertEqual(zero.number("quantity"),0)
    }
    func testOrdersDistinctAcrossDevices() {
        let a: JSON = ["deviceId":"a","localId":1], b: JSON = ["deviceId":"b","localId":1]
        XCTAssertNotEqual(orderKey(a),orderKey(b))
    }
}
