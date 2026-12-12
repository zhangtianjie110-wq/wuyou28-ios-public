#if DEBUG
import Foundation
import UIKit

/// No network fallback. Optional task mutation tests change process memory only.
final class NativeFixtureProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var memoryTasks:[[String:Any]]?
    private static let failureLock = NSLock()
    private static var taskReads = 0
    private let workLock = NSLock()
    private var delivery:DispatchWorkItem?
    private var stopped = false
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        let verb = request.httpMethod ?? "GET"
        let taskTests = ProcessInfo.processInfo.arguments.contains("--task-mutations")
        let accountTests = ProcessInfo.processInfo.arguments.contains("--account-mutations") || ProcessInfo.processInfo.arguments.contains("--isolated-auth")
        guard verb == "GET" || taskTests || accountTests else { respond(url,403,["detail":"隔离验收禁止业务写请求"]);return }
        if verb == "GET",url.path == "/api/combination-tasks",ProcessInfo.processInfo.arguments.contains("--fail-refresh") {
            Self.failureLock.lock();Self.taskReads += 1;let fail = Self.taskReads>1;Self.failureLock.unlock()
            if fail { respond(url,503,["detail":"演示网络故障，旧内容保留"]);return }
        }
        if url.path == "/api/session",ProcessInfo.processInfo.arguments.contains("--isolated-login") {
            respond(url,401,["detail":"请登录"]);return
        }
        guard let file = Bundle.main.url(forResource:"native-responses",withExtension:"json"),
              let raw = try? Data(contentsOf:file),
              let all = try? JSONSerialization.jsonObject(with:raw) as? [String:[String:Any]] else {
            respond(url,500,["detail":"隔离夹具未加载"]);return
        }
        if verb == "GET",ProcessInfo.processInfo.arguments.contains("--home-display-data") {
            if url.path == "/api/account" {
                let image = UIGraphicsImageRenderer(size:CGSize(width:32,height:32)).image { context in
                    UIColor.systemRed.setFill();context.fill(CGRect(x:0,y:0,width:32,height:32))
                }
                let avatar = "data:image/png;base64,"+image.pngData()!.base64EncodedString()
                respond(url,200,["profile":["nickname":"测试头像","avatar_image":avatar]]);return
            }
            if url.path == "/api/overview" {
                var body = all["/api/overview"]?["body"] as? [String:Any] ?? [:]
                body["draws"] = ["items":[["nbr":"3509148","time":"2026-11-21 12:38:30","number":"0+7+8=15","result":15]]]
                respond(url,200,body);return
            }
        }
        if let result = NativeFlowFixtures.response(request,all) { respond(url,result.0,result.1);return }
        if taskTests,handleTaskTest(url,verb,all) { return }
        guard verb == "GET" else { respond(url,403,["detail":"隔离验收禁止此写请求"]);return }
        var parts = URLComponents(url:url,resolvingAgainstBaseURL:false)!
        parts.queryItems = parts.queryItems?.sorted { $0.name < $1.name }
        // Exercise search/filter/page semantics instead of silently returning
        // an unrelated first fixture when a query changes.
        if url.path == "/api/auto-simulation/conditions",
           let base = all["/api/auto-simulation/conditions?direction=desc&filter=all&page=1"],
           var body = base["body"] as? [String:Any],var rows = body["items"] as? [[String:Any]] {
            if ProcessInfo.processInfo.arguments.contains("--paged-conditions"),let original = rows.first {
                rows = (1...60).map { index in var row = original;row["number"] = String(format:"S%04d",index);row["key"] = "fixture:\(index)";return row }
            }
            for index in rows.indices {
                if ProcessInfo.processInfo.arguments.contains("--home-display-data"),index == 0 { rows[index]["label"] = "B小双 → 和12 → B1" }
                if let key = rows[index]["key"] as? String,let saved = NativeFlowFixtures.favoriteStatus(key) { rows[index]["saved"] = saved }
            }
            let params = Dictionary((parts.queryItems ?? []).map { ($0.name,$0.value ?? "") },uniquingKeysWith:{ _,last in last })
            if ProcessInfo.processInfo.arguments.contains("--sorting-data"),rows.count >= 2 {
                rows[0]["settledAccuracy"] = 0.8;rows[0]["odds"] = 10;rows[0]["attempts"] = 2
                rows[1]["settledAccuracy"] = 0.4;rows[1]["odds"] = 20;rows[1]["attempts"] = 5
            }
            if params["filter"] == "favorites" { rows = rows.filter { $0["saved"] as? Bool == true } }
            let query = (params["search"] ?? "").lowercased()
            if !query.isEmpty { rows = rows.filter { (String(describing:$0["number"] ?? "")+" "+String(describing:$0["label"] ?? "")).lowercased().contains(query) } }
            let page = max(1,Int(params["page"] ?? "1") ?? 1),size = body["pageSize"] as? Int ?? 25
            let field = ["odds":"odds","accuracy":"settledAccuracy","progress":"attempts"][params["sort"] ?? ""]
            if let field { rows.sort {
                let a = ($0[field] as? NSNumber)?.doubleValue ?? -Double.infinity
                let b = ($1[field] as? NSNumber)?.doubleValue ?? -Double.infinity
                return a == b ? String(describing:$0["number"] ?? "") < String(describing:$1["number"] ?? "") : a > b
            } }
            body["total"] = rows.count;body["page"] = page;body["items"] = Array(rows.dropFirst((page-1)*size).prefix(size))
            respond(url,200,body);return
        }
        if url.path == "/api/combination-tasks",ProcessInfo.processInfo.arguments.contains("--extended-lists"),
           let base = all.first(where:{ $0.key.hasPrefix("/api/combination-tasks?") }),
           var body = base.value["body"] as? [String:Any],let rows = body["items"] as? [[String:Any]],let original = rows.first {
            body["items"] = (100..<114).map { index -> [String:Any] in
                var row = original;row["id"] = index;row["name"] = "演示滚动任务 \(index)";return row
            }+rows
            respond(url,200,body);return
        }
        let exact = url.path+(parts.percentEncodedQuery.map { "?"+$0 } ?? "")
        if let entry = all[exact], let body = entry["body"] { respond(url,entry["status"] as? Int ?? 200,body);return }
        if let matching = all.first(where:{ String($0.key.split(separator:"?",maxSplits:1)[0]) == url.path }), let body = matching.value["body"] {
            respond(url,matching.value["status"] as? Int ?? 200,body);return
        }
        respond(url,404,["detail":"缺少验收夹具："+url.path])
    }
    private func handleTaskTest(_ url:URL,_ verb:String,_ all:[String:[String:Any]]) -> Bool {
        Self.lock.lock();defer { Self.lock.unlock() }
        guard let base = all.first(where:{ $0.key.hasPrefix("/api/combination-tasks?") })?.value["body"] as? [String:Any],
              let original = base["items"] as? [[String:Any]],let example = original.first,
              let settings = example["settings"] as? [String:Any],let key = settings["key"] as? String else { return false }
        if Self.memoryTasks == nil { Self.memoryTasks = original }
        let newKey = String(key.dropLast())+"2"
        if verb == "GET",url.path == "/api/combination-tasks" {
            var body = base;body["items"] = Self.memoryTasks!
            var favorites = body["favorites"] as? [String:Any] ?? [:]
            var names = favorites["names"] as? [String:String] ?? [:];names[newKey] = "S0003"
            favorites["names"] = names;body["favorites"] = favorites
            respond(url,200,body);return true
        }
        if verb == "GET",url.path == "/api/account/telegram" {
            respond(url,200,["connected":false,"targets":[["chat_id":123456]]]);return true
        }
        if verb == "GET",url.path == "/api/combination-entry" {
            respond(url,200,["total_attempts":8,"remaining_attempts":8]);return true
        }
        if verb == "GET",url.path == "/api/combination-tasks/3/records" { respond(url,200,["items":[],"total":0,"has_more":false]);return true }
        guard verb != "GET" else { return false }
        if verb == "DELETE",url.path.hasPrefix("/api/tasks/"),let id = Int(url.lastPathComponent),
           URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.contains(where:{ $0.name == "delete_records" && $0.value == "false" }) == true {
            Self.memoryTasks!.removeAll { $0["id"] as? Int == id };respond(url,200,["ok":true]);return true
        }
        var data = request.httpBody
        if data == nil,let stream = request.httpBodyStream {
            stream.open();defer { stream.close() };var bytes = [UInt8](repeating:0,count:1024);var result = Data()
            while stream.hasBytesAvailable { let count = stream.read(&bytes,maxLength:bytes.count);if count <= 0 { break };result.append(contentsOf:bytes.prefix(count)) }
            data = result
        }
        guard let data,let payload = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any] else { respond(url,422,["detail":"隔离请求缺少数据"]);return true }
        if verb == "PATCH",url.path.hasPrefix("/api/tasks/"),let id = Int(url.lastPathComponent),
           let index = Self.memoryTasks!.firstIndex(where:{ $0["id"] as? Int == id }),let state = payload["state"] as? String,["running","paused"].contains(state) {
            // Never execute a runner or contact an external order exit.
            Self.memoryTasks![index]["state"] = state;respond(url,200,Self.memoryTasks![index]);return true
        }
        if verb == "POST",url.path == "/api/client/tasks",let newSettings = payload["settings"] as? [String:Any],let newName = payload["name"] as? String {
            if let id = payload["task_id"] as? Int,let index = Self.memoryTasks!.firstIndex(where:{ $0["id"] as? Int == id }) {
                Self.memoryTasks![index]["settings"] = newSettings;Self.memoryTasks![index]["name"] = newName
                respond(url,201,["id":id,"state":Self.memoryTasks![index]["state"] ?? "paused"])
            } else {
                guard !Self.memoryTasks!.contains(where:{ ($0["settings"] as? [String:Any])?["key"] as? String == newSettings["key"] as? String }) else { respond(url,409,["detail":"该条件已有任务，请从任务列表打开并编辑"]);return true }
                var row = example;row["id"] = 3;row["name"] = newName;row["settings"] = newSettings;row["state"] = "paused"
                Self.memoryTasks!.insert(row,at:0);respond(url,201,["id":3,"state":"paused"])
            }
            return true
        }
        respond(url,403,["detail":"隔离验收禁止此写请求"]);return true
    }
    private func respond(_ url:URL,_ code:Int,_ object:Any) {
        if request.httpMethod == "GET",url.path != "/api/session",ProcessInfo.processInfo.arguments.contains("--slow-reads") {
            // Deliberate test impairment only. Production requests never use it.
            let work = DispatchWorkItem { [weak self] in self?.deliver(url,code,object) }
            workLock.lock();delivery = work;let cancelled = stopped;workLock.unlock()
            if !cancelled { DispatchQueue.global().asyncAfter(deadline:.now()+2,execute:work) }
            return
        }
        deliver(url,code,object)
    }
    private func deliver(_ url:URL,_ code:Int,_ object:Any) {
        workLock.lock();let cancelled = stopped;workLock.unlock();guard !cancelled else { return }
        let response = HTTPURLResponse(url:url,statusCode:code,httpVersion:nil,headerFields:["Content-Type":"application/json"])!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        if let data = try? JSONSerialization.data(withJSONObject:object) { client?.urlProtocol(self,didLoad:data) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() { workLock.lock();stopped = true;delivery?.cancel();workLock.unlock() }
}
#endif
