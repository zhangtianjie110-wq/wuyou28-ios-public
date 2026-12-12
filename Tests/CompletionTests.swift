import XCTest
@testable import Wuyou28

@MainActor
final class CompletionTests:XCTestCase {
    private func client()->API {
        let config = URLSessionConfiguration.ephemeral;config.protocolClasses = [StubProtocol.self]
        return API(configuration:config,restore:false)
    }
    func testDeletionPreservesRecordsAndRejectsStaleConfirmation() async throws {
        var account = 1,writes = 0
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" { return (200,"{\"csrf\":\"test\",\"user\":{\"id\":\(account)}}") }
            if request.httpMethod == "DELETE" {
                writes += 1
                XCTAssertEqual(request.url!.path,"/api/tasks/2")
                XCTAssertEqual(URLComponents(url:request.url!,resolvingAgainstBaseURL:false)?.queryItems,[URLQueryItem(name:"delete_records",value:"false")])
                return (200,"{\"ok\":true}")
            }
            return (200,#"{"items":[{"id":2,"state":"paused","name":"KeepHistory"}]}"#)
        }
        let model = NativeSession(api:client());await model.restore();await model.load(Endpoints.tasks)
        let task = model.resource(Endpoints.tasks).value["items"].rows[0]
        let intent = TaskControlIntent(task:task,authorizationID:model.authorizationID)
        try await intent.delete(in:model);XCTAssertEqual(writes,1)
        let stale = TaskControlIntent(task:task,authorizationID:model.authorizationID)
        account = 2;await model.restore();await model.load(Endpoints.tasks)
        do { try await stale.delete(in:model);XCTFail("Other account confirmation was accepted") } catch is CancellationError {}
        XCTAssertEqual(writes,1)
    }
    func testPasswordChangeClearsPrivateCachesWithoutLogoutWrite() async throws {
        var paths:[String] = []
        StubProtocol.handler = { request in
            paths.append(request.url!.path)
            if request.url!.path == "/api/session" { return (200,#"{"csrf":"test","user":{"id":1}}"#) }
            return (200,#"{"items":[{"id":1}]}"#)
        }
        let model = NativeSession(api:client());await model.restore();await model.load("/api/account")
        _ = try await model.write("/api/settings/password",body:["current_password":.string("test"),"new_password":.string("new-password")],authorizationID:model.authorizationID)
        model.passwordChanged()
        XCTAssertFalse(model.signedIn);XCTAssertTrue(model.reads.isEmpty);XCTAssertTrue(model.api.csrf.isEmpty)
        XCTAssertFalse(paths.contains("/api/logout"))
    }
    func testShanghaiDateBoundsDoNotDependOnDeviceTimezone() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-11-18T18:30:00Z"))
        XCTAssertEqual(LedgerDates.key(date),"2026-11-19")
        XCTAssertEqual(LedgerDates.bounds("day",date),["start":"2026-11-19","end":"2026-11-19"])
        XCTAssertEqual(LedgerDates.bounds("week",date),["start":"2026-11-16","end":"2026-11-22"])
        XCTAssertEqual(LedgerDates.bounds("month",date),["start":"2026-11-01","end":"2026-11-30"])
        XCTAssertTrue(LedgerDates.bounds("all",date).isEmpty)
    }
    func testRegistrationAcceptsServerSessionAndSendsMatchingCaptchaPurpose() async throws {
        var writes = 0
        StubProtocol.handler = { request in
            XCTAssertEqual(request.url!.path,"/api/register");XCTAssertEqual(request.httpMethod,"POST");writes += 1
            return (200,#"{"csrf":"registered","user":{"id":2,"username":"newuser"}}"#)
        }
        let model = NativeSession(api:client())
        try await model.register(["username":.string("newuser"),"password":.string("test-password"),"confirm_password":.string("test-password"),"invitation":.string("demo"),"captcha_id":.string("register-only"),"captcha_code":.string("2")])
        XCTAssertEqual(model.owner,"2");XCTAssertEqual(model.api.csrf,"registered");XCTAssertEqual(writes,1)
    }
}
