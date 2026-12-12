import XCTest
@testable import Wuyou28

final class StubProtocol:URLProtocol {
    static var handler:((URLRequest)throws->(Int,String))?
    override class func canInit(with request:URLRequest)->Bool { true }
    override class func canonicalRequest(for request:URLRequest)->URLRequest { request }
    override func startLoading() {
        do {
            let (code,json) = try Self.handler!(request)
            let response = HTTPURLResponse(url:request.url!,statusCode:code,httpVersion:nil,headerFields:["Content-Type":"application/json"])!
            client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
            client?.urlProtocol(self,didLoad:Data(json.utf8));client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self,didFailWithError:error) }
    }
    override func stopLoading() {}
}

@MainActor
final class TransportTests:XCTestCase {
    func testTaskDraftUsesExistingContractWithoutStartingAndPreservesSettings() throws {
        let original = try JSONValue.decode(Data(#"{"id":2,"name":"Existing","settings":{"key":"test:0","signal_plan":"original-long-gap-reference","amount":10,"budget_mode":"legacy","bet_limit":12,"private_field":"retain"}}"#.utf8))
        var draft = NativeTaskDraft(task:original);draft.window = "123456";draft.amount = "12";draft.profit = "10.25"
        let payload = try draft.payload(conditionName:"S0002")
        XCTAssertEqual(payload["task_id"],.number(2));XCTAssertNil(payload["state"])
        let settings = try XCTUnwrap(payload["settings"])
        XCTAssertEqual(settings["amount"],.number(12));XCTAssertEqual(settings["profit"],.number(Decimal(string:"10.25")!))
        XCTAssertEqual(settings["budget_mode"],.string("legacy"));XCTAssertEqual(settings["bet_limit"],.number(12))
        XCTAssertEqual(settings["private_field"],.string("retain"))
        for invalid in ["0","1.5","20001","1e2"] { draft.amount = invalid;XCTAssertThrowsError(try draft.payload(conditionName:"S0002")) }
        draft.amount = "1"
        for invalid in ["0","-1","1.001","NaN","100000001"] { draft.profit = invalid;XCTAssertThrowsError(try draft.payload(conditionName:"S0002")) }
        var fresh = NativeTaskDraft();fresh.key = "test:1";fresh.window = "123456"
        let create = try fresh.payload(conditionName:"S0003")
        XCTAssertEqual(create["task_id"],.null);XCTAssertNil(create["state"])
        XCTAssertEqual(create["settings"]?["budget_mode"],.string("principal"))
    }
    func testTaskConfirmationCannotWriteAfterAccountOrStateChanges() async throws {
        var account = 1,varState = "paused",writes = 0
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" { return (200,"{\"csrf\":\"test\",\"user\":{\"id\":\(account)}}") }
            if request.httpMethod != "GET" { writes += 1;return (200,"{}") }
            return (200,"{\"items\":[{\"id\":2,\"state\":\"\(varState)\"}]}")
        }
        let model = NativeSession(api:client());await model.restore();await model.load(Endpoints.tasks)
        let task = model.resource(Endpoints.tasks).value["items"].rows[0]
        let first = TaskControlIntent(task:task,authorizationID:model.authorizationID)
        varState = "running";await model.load(Endpoints.tasks)
        do { try await first.perform(in:model);XCTFail("Stale task state accepted") } catch is CancellationError {} 
        varState = "paused";await model.load(Endpoints.tasks)
        let second = TaskControlIntent(task:task,authorizationID:model.authorizationID)
        account = 2;await model.restore();await model.load(Endpoints.tasks)
        do { try await second.perform(in:model);XCTFail("Other account accepted") } catch is CancellationError {}
        XCTAssertEqual(writes,0)
    }
    func client()->API {
        let config = URLSessionConfiguration.ephemeral;config.protocolClasses = [StubProtocol.self]
        return API(configuration:config,restore:false)
    }
    func testRejectsForeignOriginsAndWebDocuments() async throws {
        StubProtocol.handler = { _ in XCTFail("Must reject before request");return (200,"{}") }
        for path in ["https://evil.example/api/login","//evil.example/api/login","/selected/","/api/../../selected/","/api/test#fragment"] {
            do { _ = try await client().request(path);XCTFail("Accepted "+path) }
            catch { XCTAssertTrue(error is APIError) }
        }
    }
    func testWritesCarryCSRFAndAreNotRetried() async throws {
        let api = client();api.csrf = "isolated-csrf";var count = 0
        StubProtocol.handler = { req in
            count += 1
            XCTAssertEqual(req.httpMethod,"PATCH")
            XCTAssertEqual(req.value(forHTTPHeaderField:"X-CSRF-Token"),"isolated-csrf")
            XCTAssertEqual(req.value(forHTTPHeaderField:"Origin"),"https://wuyoujnd28.com")
            return (503,#"{"detail":"隔离出口不可用"}"#)
        }
        do { _ = try await api.request("/api/combination-favorites",body:["key":.string("a:0")],method:"PATCH");XCTFail() }
        catch let error as APIError { XCTAssertEqual(error.status,503) }
        XCTAssertEqual(count,1)
    }
    func testNullMoneyIsNeverConvertedToZero() throws {
        let data = try JSONValue.decode(Data(#"{"pnl":null,"balance":1234.56}"#.utf8))
        XCTAssertEqual(Display.money(data["pnl"],cents:true),"—")
        XCTAssertEqual(data["balance"].decimal,Decimal(string:"1234.56"))
    }
    func testSessionRestorationAndLogoutClearAccountReads() async throws {
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" { return (200,#"{"csrf":"test","user":{"id":1,"username":"演示"}}"#) }
            return (200,#"{"items":[{"id":99}]}"#)
        }
        let model = NativeSession(api:client());await model.restore()
        XCTAssertTrue(model.signedIn)
        await model.load("/api/tasks")
        XCTAssertEqual(model.resource("/api/tasks").value["items"].rows.count,1)
        try await model.logout()
        XCTAssertFalse(model.signedIn);XCTAssertTrue(model.reads.isEmpty)
    }
    func testAccountChangeAndQueryIdentityDoNotReuseOtherLists() async throws {
        var account = 1
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" {
                return (200,"{\"csrf\":\"test\",\"user\":{\"id\":\(account)}}")
            }
            let query = URLComponents(url:request.url!,resolvingAgainstBaseURL:false)?.queryItems ?? []
            let page = query.first { $0.name == "page" }?.value ?? "1"
            return (200,"{\"page\":\(page),\"account\":\(account)}")
        }
        let model = NativeSession(api:client());await model.restore()
        let first = "/api/auto-simulation/conditions?page=1&filter=all"
        let second = "/api/auto-simulation/conditions?page=2&filter=favorites"
        await model.load(first);await model.load(second)
        XCTAssertEqual(model.resource(first).value["page"].integer,1)
        XCTAssertEqual(model.resource(second).value["page"].integer,2)
        account = 2;await model.restore()
        XCTAssertTrue(model.reads.isEmpty)
        await model.load(first)
        XCTAssertEqual(model.resource(first).value["account"].integer,2)
        XCTAssertTrue(model.resource(second).value.isNull)
    }
    func testRefreshFailureRetainsVisibleDataAndWriteDoesNotBlankIt() async throws {
        var failReads = false
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" { return (200,#"{"csrf":"test","user":{"id":1}}"#) }
            if request.httpMethod != "GET" { return (200,#"{"ok":true}"#) }
            return failReads ? (503,#"{"detail":"隔离网络故障"}"#) : (200,#"{"items":[{"id":99}]}"#)
        }
        let model = NativeSession(api:client());await model.restore();await model.load("/api/tasks")
        _ = try await model.write("/api/combination-favorites",body:["saved":.bool(true)],method:"PATCH")
        XCTAssertEqual(model.resource("/api/tasks").value["items"].rows.count,1)
        failReads = true;await model.load("/api/tasks")
        XCTAssertEqual(model.resource("/api/tasks").value["items"].rows.count,1)
        XCTAssertNotNil(model.resource("/api/tasks").error)
        XCTAssertFalse(model.resource("/api/tasks").loading)
    }
}
