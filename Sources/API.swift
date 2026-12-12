import Foundation
import Security

// Preserve unknown fields, but never coerce a missing financial value to zero.
enum JSONValue: Codable, Equatable, Sendable {
    case object([String: JSONValue]), array([JSONValue]), string(String), number(Decimal), bool(Bool), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Decimal.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    subscript(_ key: String) -> JSONValue { if case .object(let v) = self { return v[key] ?? .null }; return .null }
    var rows: [JSONValue] { if case .array(let v) = self { return v }; return [] }
    var text: String {
        switch self {
        case .string(let v): return v
        case .number(let v): return NSDecimalNumber(decimal: v).stringValue
        case .bool(let v): return v ? "是" : "否"
        default: return "—"
        }
    }
    var decimal: Decimal? { if case .number(let v) = self { return v }; return nil }
    var double: Double? { decimal.map { NSDecimalNumber(decimal: $0).doubleValue } }
    var integer: Int? { double.flatMap { $0.isFinite && $0 >= Double(Int.min) && $0 < Double(Int.max) ? Int($0) : nil } }
    var flag: Bool { self == .bool(true) }
    var isNull: Bool { self == .null }
    static func decode(_ data: Data) throws -> JSONValue { try JSONDecoder().decode(Self.self, from: data) }
}

struct APIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { message }
}

enum SecureSession {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.wuyou28.native.session", kSecAttrAccount as String: "cookies"]
    }
    static func read() -> Data? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }
    static func save(_ data: Data) throws {
        let attributes: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let inserted = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
            guard inserted == errSecSuccess else { throw APIError(status: Int(inserted), message: "无法安全保存登录，请重试") }
        } else if status != errSecSuccess {
            throw APIError(status: Int(status), message: "无法安全保存登录，请重试")
        }
    }
    static func clear() { SecItemDelete(query as CFDictionary) }
}

private struct SavedCookie: Codable {
    let name: String
    let value: String
    let domain: String
    let path: String
    let expires: Date
}

@MainActor
final class API {
    static let origin = URL(string: "https://wuyoujnd28.com")!
    private let session: URLSession
    private let cookies: HTTPCookieStorage
    private let redirectGuard = NoRedirects()
    var csrf = ""

    init(configuration: URLSessionConfiguration = .ephemeral, restore: Bool = true) {
        // Ephemeral storage keeps session tokens out of plaintext disk cookie stores.
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 35
        configuration.httpShouldSetCookies = true
        guard let storage = configuration.httpCookieStorage else { preconditionFailure("Ephemeral cookie storage is required") }
        cookies = storage
        configuration.httpCookieStorage = cookies
        session = URLSession(configuration: configuration, delegate: redirectGuard, delegateQueue: nil)
        if restore, let data = SecureSession.read(),
           let saved = try? JSONDecoder().decode([SavedCookie].self, from: data) {
            for item in saved where item.expires > Date() && item.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")) == Self.origin.host {
                if let cookie = HTTPCookie(properties: [.name: item.name, .value: item.value,
                    .domain: item.domain, .path: item.path, .expires: item.expires, .secure: "TRUE"]) {
                    cookies.setCookie(cookie)
                }
            }
        }
    }

    func request(_ path: String, body: [String: JSONValue]? = nil, method: String? = nil) async throws -> JSONValue {
        let verb = method ?? (body == nil ? "GET" : "POST")
        guard ["GET", "POST", "PUT", "PATCH", "DELETE"].contains(verb),
              path.hasPrefix("/api/") || path == "/healthz" || path.hasPrefix("/combination/occurrences.json?") || path.hasPrefix("/combination/occurrence-detail.json?"),
              !path.contains("\\"), !path.contains("#"), !path.contains(".."),
              let url = URL(string: path, relativeTo: Self.origin)?.absoluteURL,
              url.host == Self.origin.host, url.scheme == "https", (url.port == nil || url.port == 443),
              url.user == nil, url.password == nil else {
            throw APIError(status: 0, message: "服务器地址无效")
        }
        var req = URLRequest(url: url)
        req.httpMethod = verb
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Wuyou28-Native/SwiftUI", forHTTPHeaderField: "X-Client")
        if verb != "GET" {
            req.setValue(Self.origin.absoluteString, forHTTPHeaderField: "Origin")
            if !csrf.isEmpty { req.setValue(csrf, forHTTPHeaderField: "X-CSRF-Token") }
        }
        if let body {
            req.httpBody = try JSONEncoder().encode(body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse,
              http.url?.host == Self.origin.host, http.url?.scheme == "https",
              http.url?.port == nil || http.url?.port == 443 else {
            throw APIError(status: 0, message: "服务器响应无效")
        }
        let json = await Self.decodeResponse(data)
        guard (200..<300).contains(http.statusCode) else {
            let message: String
            if let json, case .string(let detail) = json["detail"] { message = detail }
            else { message = "服务暂时不可用（\(http.statusCode)）" }
            throw APIError(status: http.statusCode, message: message)
        }
        guard let json else { throw APIError(status: 0, message: "服务器返回的数据格式不正确") }
        return json
    }

    private nonisolated static func decodeResponse(_ data:Data) async -> JSONValue? {
        try? JSONValue.decode(data)
    }

    func persist() throws {
        let saved = (cookies.cookies(for: Self.origin) ?? []).compactMap { cookie -> SavedCookie? in
            guard let expires = cookie.expiresDate, cookie.isSecure else { return nil }
            return SavedCookie(name: cookie.name, value: cookie.value, domain: cookie.domain, path: cookie.path, expires: expires)
        }
        try SecureSession.save(JSONEncoder().encode(saved))
    }
    func clear() {
        csrf = ""
        for cookie in cookies.cookies(for: Self.origin) ?? [] { cookies.deleteCookie(cookie) }
        SecureSession.clear()
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum Display {
    static func money(_ value: JSONValue, cents: Bool = false) -> String {
        guard var amount = value.decimal else { return "—" }
        if cents { amount /= 100 }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f.string(from: NSDecimalNumber(decimal: amount)) ?? "—"
    }
    static func orderStatus(_ row: JSONValue) -> String {
        if row["acceptance"].text == "CANCELLED" { return "已取消" }
        if row["delivery"].text == "NOT_SENT" { return "未发送" }
        if row["delivery"].text == "UNKNOWN" { return "发送待核对" }
        if row["acceptance"].text == "REJECTED" { return "已拒绝" }
        if row["acceptance"].text == "ACCEPTED" {
            if row["pnl"].isNull { return "待结算" }
            return ["HIT": "已中奖", "MISS": "未中", "REFUND": "已返本"][row["outcome"].text] ?? "已结算"
        }
        return "等待受理"
    }
    static func prediction(_ row: JSONValue) -> String {
        let legs: JSONValue
        if case .string(let raw) = row["legs"] { legs = (try? JSONValue.decode(Data(raw.utf8))) ?? .null }
        else { legs = row["legs"] }
        let labels = legs.rows.compactMap { $0.rows.first?.text.uppercased() }
        return labels.isEmpty ? "—" : labels.joined(separator: " / ")
    }
    static func numbers(_ row: JSONValue) -> [Int] {
        let expression = row["number"].text.split(separator:"=",omittingEmptySubsequences:false)
        guard expression.count == 1 || expression.count == 2 else { return [] }
        let components = expression[0].split(separator:"+",omittingEmptySubsequences:false)
        guard components.count == 3 else { return [] }
        let parts = components.compactMap { Int($0.trimmingCharacters(in:.whitespacesAndNewlines)) }
        guard parts.count == 3,parts.allSatisfy({ (0...9).contains($0) }) else { return [] }
        if expression.count == 2 {
            guard Int(expression[1].trimmingCharacters(in:.whitespacesAndNewlines)) == parts.reduce(0,+) else { return [] }
        }
        return parts
    }

    static func conditionLabel(_ value:JSONValue) -> String {
        value.text.components(separatedBy:"→").map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator:" ")
    }
}
