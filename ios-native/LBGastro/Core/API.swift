import Foundation

struct APIError: LocalizedError {
    let status: Int; let message: String
    var errorDescription: String? { message }
}
struct Reply { let data: JSON?; let etag: String? }
final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
final class OwnerAPI {
    static let base = URL(string:"https://api-gastro.lbcodeworks.com.ar")!
    private let session: URLSession
    init() {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15; c.timeoutIntervalForResource = 50
        c.urlCache = nil; c.httpCookieStorage = nil; c.httpShouldSetCookies = false
        session = URLSession(configuration:c, delegate:NoRedirect(), delegateQueue:nil)
    }
    private func request(_ route: String, method: String = "GET", token: String? = nil, query: [String:String] = [:], payload: JSON? = nil, etag: String? = nil, excel: Bool = false) async throws -> (Data, HTTPURLResponse) {
        var c = URLComponents(url: Self.base, resolvingAgainstBaseURL:false)!
        c.path = "/v1/owner/" + route
        if !query.isEmpty { c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name:$0.key,value:$0.value) } }
        guard let url = c.url else { throw APIError(status:0,message:"Dirección inválida.") }
        var r = URLRequest(url:url); r.httpMethod = method
        r.setValue(excel ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "application/json", forHTTPHeaderField:"Accept")
        if let token = token { r.setValue("Bearer " + token, forHTTPHeaderField:"Authorization") }
        if let etag = etag { r.setValue(etag,forHTTPHeaderField:"If-None-Match") }
        if let payload = payload { r.httpBody = try JSONSerialization.data(withJSONObject:payload); r.setValue("application/json",forHTTPHeaderField:"Content-Type") }
        do {
            let (bytes,response) = try await session.data(for:r)
            guard let h = response as? HTTPURLResponse else { throw APIError(status:0,message:"Respuesta inválida.") }
            guard h.statusCode == 200 || (h.statusCode == 304 && etag != nil) else {
                let obj = (try? JSONSerialization.jsonObject(with:bytes)) as? JSON
                throw APIError(status:h.statusCode,message:obj?.string("error","No pudimos consultar el servidor.") ?? "No pudimos consultar el servidor.")
            }
            return (bytes,h)
        } catch let e as APIError { throw e }
        catch { if Task.isCancelled { throw CancellationError() }; throw APIError(status:0,message:"No hay conexión con LB Gastro. Revisá tu conexión.") }
    }
    func json(_ route: String, method: String = "GET", token: String? = nil, query: [String:String] = [:], payload: JSON? = nil, etag: String? = nil) async throws -> Reply {
        let (bytes,h) = try await request(route,method:method,token:token,query:query,payload:payload,etag:etag)
        let tag = h.value(forHTTPHeaderField:"ETag")
        if h.statusCode == 304 { return Reply(data:nil,etag:tag ?? etag) }
        guard let obj = (try? JSONSerialization.jsonObject(with:bytes)) as? JSON else { throw APIError(status:0,message:"Respuesta no válida del servidor.") }
        return Reply(data:obj,etag:tag)
    }
    func login(_ user: String, _ password: String, remember: Bool) async throws -> JSON {
        var p: JSON = ["username":user,"password":password]; if remember { p["rememberBiometric"] = true }
        return try await json("login",method:"POST",payload:p).data ?? [:]
    }
    func password(_ token: String, _ current: String, _ next: String) async throws {
        _ = try await json("password",method:"POST",token:token,payload:["currentPassword":current,"password":next])
    }
    func logout(_ token: String) async { _ = try? await json("logout",method:"POST",token:token) }
    func shifts(_ token: String, day: String) async throws -> JSON {
        try await json("cash-shifts",token:token,query:["day":day]).data ?? [:]
    }
    func excel(_ token: String, from: String, to: String) async throws -> Data {
        let (bytes,_) = try await request("export.xlsx",token:token,query:["from":from,"to":to],excel:true)
        guard bytes.count >= 4, Array(bytes.prefix(2)) == [80,75] else { throw APIError(status:0,message:"Archivo Excel no válido.") }
        return bytes
    }
}
