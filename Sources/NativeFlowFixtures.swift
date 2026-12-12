#if DEBUG
import Foundation

/// Process-memory-only account/ledger fixtures. This transport never opens a
/// network connection or reads credentials. Mutations require explicit flags.
enum NativeFlowFixtures {
    private static let lock = NSLock()
    private static var profile:[String:Any]?
    private static var prefs:[String:Any] = ["task":true,"connection":true,"pending":true]
    private static var signedIn = false
    private static var connected = true
    private static var targets:[[String:Any]] = [["chat_id":"123456","chat_title":"演示窗口"]]
    private static var readIDs:Set<Int> = []
    private static var hiddenThrough = 0
    private static var favoriteKeys:[String]?
    private static var telegramState = "disconnected"
    private static var polls = 0
    static func favoriteStatus(_ key:String)->Bool? { lock.lock();defer { lock.unlock() };return favoriteKeys.map { $0.contains(key) } }

    static func response(_ request:URLRequest,_ all:[String:[String:Any]]) -> (Int,Any)? {
        guard let url = request.url else { return nil }
        lock.lock();defer { lock.unlock() }
        let args = ProcessInfo.processInfo.arguments,verb = request.httpMethod ?? "GET",path = url.path
        let account = args.contains("--account-mutations"),auth = args.contains("--isolated-auth")
        let telegramLogin = args.contains("--telegram-login")
        let params = Dictionary((URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems ?? []).map { ($0.name,$0.value ?? "") },uniquingKeysWith:{ _,new in new })
        func body(_ key:String)->[String:Any] { all[key]?["body"] as? [String:Any] ?? [:] }
        if auth {
            if path == "/api/session" { return signedIn ? (200,body("/api/session")) : (401,["detail":"请登录"]) }
            if path == "/api/login" || path == "/api/register" {
                let input = payload(request)
                guard input["captcha_code"] as? String == "2" else { return (400,["detail":"验证码不正确"]) }
                if path == "/api/login",input["password"] as? String != "test-password" { return (401,["detail":"账号或密码不正确"]) }
                signedIn = true;return (200,body("/api/session"))
            }
            if path == "/api/logout" { signedIn = false;return (200,["ok":true]) }
        }
        if verb == "GET" {
            if path == "/healthz" { return (200,["status":"ok"]) }
            if path == "/api/auth/captcha",params["purpose"] == "register" { return (200,body("/api/auth/captcha?purpose=login")) }
            if path == "/api/client/notifications" { return (200,prefs) }
            if path == "/api/account",account { var value = body(path);value["profile"] = profile ?? value["profile"];return (200,value) }
            if path == "/api/account/telegram",account {
                if telegramLogin {
                    if telegramState == "qr" { polls += 1;if polls>1 { telegramState = "password" } }
                    return (200,["connected":telegramState == "connected","state":telegramState,"account":["id":"demo","title":"演示连接"],"targets":targets,"error":"","login_id":"fixture-flow","qr_image":body("/api/auth/captcha?purpose=login")["image"] ?? ""])
                }
                return (200,["connected":connected,"state":connected ? "connected" : "disconnected","account":["id":"demo","title":"演示连接"],"targets":targets,"error":""])
            }
            if path == "/api/combination-favorites" {
                var value = body(path);if let favoriteKeys { value["keys"] = favoriteKeys };return (200,value)
            }
            if path == "/api/auto-simulation/condition" {
                let rows = body("/api/auto-simulation/conditions?direction=desc&filter=all&page=1")["items"] as? [[String:Any]] ?? []
                guard let base = rows.first(where:{ $0["key"] as? String == params["key"] }) else { return (404,["detail":"条件不存在"]) }
                let names = ["长间隔","精细间隔","偏冷遗漏","连续入场"]
                let plans = ["original-long-gap-reference","refinement-challenger","cold-comparator","continuous-baseline"]
                let items = (0..<4).map { i -> [String:Any] in var row = base;row["planName"] = names[i];row["plan"] = plans[i];return row }
                return (200,["items":items])
            }
            if path == "/combination/occurrences.json" {
                let hits:[[String:Any]] = (0..<30).map { index in
                    ["gap":4+(index*13)%39,"end":[String(202611190000+index*3),"2026-11-19 18:00"]]
                }
                return (200,["ready":true,"key":params["key"] ?? "","hits":hits])
            }
            if path == "/api/funds/history" {
                let points:[[String:Int]] = (0..<12).map { index in ["balance":12000+index*20,"observed_at":1795046400+index*1800] }
                return (200,["items":points])
            }
            if path == "/api/draws" {
                let base:[String:Any] = ["nbr":"202611190600","number":"8 + 3 + 0 = 11","time":"18:00:00"]
                var rows:[[String:Any]] = (0..<120).map { index in var row = base;row["nbr"] = String(202611190600-index);return row }
                if let issue = params["issue"],!issue.isEmpty { rows = rows.filter { String(describing:$0["nbr"] ?? "").contains(issue) } }
                let page = max(1,Int(params["page"] ?? "1") ?? 1),size = Int(params["page_size"] ?? "50") ?? 50
                return (200,["items":Array(rows.dropFirst((page-1)*size).prefix(size)),"total":rows.count,"pageSize":size,"page":page])
            }
            if path == "/combination/occurrence-detail.json" { return (200,["draws":(0..<8).map { index in [String((Int(params["issue"] ?? "") ?? 202611190600)+index),"2026-11-19 18:00","8 + 3 + 0","11"] }]) }
            if path == "/api/client/records",args.contains("--ledger-pages") {
                let original = body(path)["items"] as? [[String:Any]] ?? []
                var allRows = original
                if let example = original.first {
                    allRows = (0..<45).map { i in var r = example;r["id"] = 100-i;r["issue"] = String(202611190600-i);r["created_at"] = "2026-11-19T10:00:00+00:00";r["pnl"] = i%3 == 0 ? NSNull() : (i%2 == 0 ? 980 : -1000);return r }
                }
                if let start = params["start"],start > "2026-11-19" { allRows = [] }
                if let end = params["end"],end < "2026-11-19" { allRows = [] }
                if let key = params["key"],!key.isEmpty {
                    let tasks = all.first(where:{ $0.key.hasPrefix("/api/combination-tasks?") })?.value["body"] as? [String:Any] ?? [:]
                    let ids = (tasks["items"] as? [[String:Any]] ?? []).filter { ($0["settings"] as? [String:Any])?["key"] as? String == key }.compactMap { $0["id"] as? Int }
                    allRows = allRows.filter { ids.contains($0["task_id"] as? Int ?? 0) }
                }
                let confirmed = allRows.compactMap { $0["pnl"] as? Int }
                let summary:[String:Any] = ["count":allRows.count,"confirmed_count":confirmed.count,"pending":allRows.count-confirmed.count,"confirmed_pnl":confirmed.isEmpty ? NSNull() : confirmed.reduce(0,+)]
                let filtered = allRows.filter { r in
                    let pending = r["pnl"] is NSNull
                    return (params["filter"] != "pending" || pending) && (params["filter"] != "settled" || !pending)
                }.filter { ($0["id"] as? Int ?? 0) < (Int(params["before"] ?? "") ?? Int.max) }
                return (200,["items":Array(filtered.prefix(20)),"summary":summary,"has_more":filtered.count>20,"next_before":filtered.count>20 ? filtered[19]["id"]! : NSNull()])
            }
            if path == "/api/client/calendar" {
                let summary = body("/api/client/records")["summary"] as? [String:Any] ?? [:]
                return (200,["items":params["month"] == "2026-11" ? [["day":"2026-11-19","confirmed_pnl":summary["confirmed_pnl"] ?? NSNull(),"count":summary["count"] ?? 0,"pending":summary["pending"] ?? 0]] : [],"timezone":"Asia/Shanghai","unit":"cents"])
            }
            if path.hasPrefix("/api/client/records/"),path.hasSuffix("/events") { return (200,["items":[["event":"ORDER_UNKNOWN","detail":"演示数据 · 待核对，未发送真实订单","observed_at":1795088270]]]) }
            if path == "/api/client/events",account {
                let events = (body(path)["items"] as? [[String:Any]] ?? []).filter { ($0["id"] as? Int ?? 0)>hiddenThrough }.map { e -> [String:Any] in var v = e;v["read"] = readIDs.contains(e["id"] as? Int ?? 0);return v }
                let rows = events.filter { e in let read = e["read"] as? Bool ?? false;return (params["filter"] != "unread" || !read) && (params["filter"] != "read" || read) }
                return (200,["items":rows,"has_more":false,"next_before":NSNull(),"unread_count":events.filter { !($0["read"] as? Bool ?? false) }.count,"unread_error_count":events.filter { !($0["read"] as? Bool ?? false) }.count])
            }
            return nil
        }
        guard account else { return nil }
        let input = payload(request)
        if telegramLogin {
            if path == "/api/account/telegram/qr" { telegramState = "qr";polls = 0;return (200,["login_id":"fixture-flow","state":"qr"]) }
            if path == "/api/account/telegram/password" { telegramState = "connected";return (200,["state":"connected","connected":true]) }
            if path == "/api/account/telegram/cancel" { telegramState = "disconnected";return (200,["state":"disconnected"]) }
        }
        if path == "/api/account/profile" { var value = profile ?? (body("/api/account")["profile"] as? [String:Any] ?? [:]);for (key,item) in input { value[key] = item };profile = value;return (200,["profile":value]) }
        if path == "/api/settings/password" {
            guard input["current_password"] as? String == "test-password" else { return (400,["detail":"当前密码不正确"]) }
            signedIn = false;return (200,["ok":true])
        }
        if path == "/api/client/notifications",verb == "PATCH" { prefs = input;return (200,prefs) }
        if path == "/api/account/telegram/search" { return (200,["chat_id":"654321","chat_title":"演示新窗口"]) }
        if path == "/api/account/telegram/targets" { targets.append(["chat_id":input["chat_id"] ?? "","chat_title":"演示新窗口"]);return (200,["ok":true]) }
        if path.hasPrefix("/api/account/telegram/targets/"),verb == "DELETE" { targets.removeAll { $0["chat_id"] as? String == url.lastPathComponent };return (200,["ok":true]) }
        if path == "/api/account/telegram",verb == "DELETE" { connected = false;return (200,["ok":true]) }
        if path == "/api/client/events/read" { readIDs.formUnion(input["ids"] as? [Int] ?? []);return (200,["ok":true]) }
        if path == "/api/client/events/clear" { hiddenThrough = max(hiddenThrough,input["through"] as? Int ?? 0);return (200,["ok":true]) }
        if path == "/api/combination-favorites" { var keys = favoriteKeys ?? (body(path)["keys"] as? [String] ?? []);if let key = input["key"] as? String { keys.removeAll { $0 == key };if input["saved"] as? Bool == true { keys.append(key) } };favoriteKeys = keys;return (200,["keys":keys]) }
        return (403,["detail":"隔离验收禁止未定义写请求"])
    }

    private static func payload(_ request:URLRequest)->[String:Any] {
        var raw = request.httpBody
        if raw == nil,let stream = request.httpBodyStream {
            stream.open();defer { stream.close() };var bytes = [UInt8](repeating:0,count:1024);var data = Data()
            while stream.hasBytesAvailable { let count = stream.read(&bytes,maxLength:bytes.count);if count<=0 { break };data.append(contentsOf:bytes.prefix(count)) };raw = data
        }
        return raw.flatMap { try? JSONSerialization.jsonObject(with:$0) as? [String:Any] } ?? [:]
    }
}
#endif
