import XCTest
import UIKit
@testable import Wuyou28

@MainActor
final class DisplayFixTests:XCTestCase {
    private func client()->API {
        let config = URLSessionConfiguration.ephemeral;config.protocolClasses = [StubProtocol.self]
        return API(configuration:config,restore:false)
    }

    func testDrawExpressionIncludesOptionalServerTotalAndRejectsMalformedNumbers() {
        for text in ["0+7+8=15","0 + 7 + 8 = 15","0+7+8"] {
            XCTAssertEqual(Display.numbers(.object(["number":.string(text)])),[0,7,8])
        }
        for text in ["0+7+8=16","0+7+8+9","0+7","0++8","0+10+8=18","0+7+8=15=15","0+7+8=",""] {
            XCTAssertTrue(Display.numbers(.object(["number":.string(text)])).isEmpty,text)
        }
        XCTAssertTrue(Display.numbers(.null).isEmpty)
    }

    func testAvatarDecodesOnlyValidInlineImageAndClearsOnReset() throws {
        let image = UIGraphicsImageRenderer(size:CGSize(width:32,height:32)).image { context in
            UIColor.systemRed.setFill();context.fill(CGRect(x:0,y:0,width:32,height:32))
        }
        let png = try XCTUnwrap(image.pngData()).base64EncodedString()
        XCTAssertNotNil(NativeAvatar.decode("data:image/png;base64,"+png))
        for source in ["", "—", "https://example.com/avatar.png", "data:image/png;base64,invalid", "data:text/html;base64,"+png] {
            XCTAssertNil(NativeAvatar.decode(source))
        }
    }

    func testConditionContentsKeepTokensWithoutArrowSeparators() {
        XCTAssertEqual(Display.conditionLabel(.string(" B小双 → 和12 → B1 ")),"B小双 和12 B1")
        XCTAssertEqual(Display.conditionLabel(.string("AC53 → 中 → A单")),"AC53 中 A单")
        XCTAssertEqual(Display.conditionLabel(.string("无箭头内容")),"无箭头内容")
    }

    func testFreshReadsAreReusedButWritesInvalidateFreshnessAndAccountChangeClearsData() async throws {
        var reads = 0,account = 1
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" { return (200,"{\"csrf\":\"test\",\"user\":{\"id\":\(account)}}") }
            if request.httpMethod != "GET" { return (200,"{}") }
            reads += 1;return (200,"{\"account\":\(account),\"value\":\(reads)}")
        }
        let session = NativeSession(api:client());await session.restore()
        let path = "/api/account"
        await session.loadIfStale([path]);await session.loadIfStale([path])
        XCTAssertEqual(reads,1)
        await session.loadIfStale([path],maximumAge:0)
        XCTAssertEqual(reads,2)
        _ = try await session.write("/api/account/profile",body:["nickname":.string("New")])
        XCTAssertEqual(session.resource(path).value["value"].integer,2,"Keep displayed data during refresh")
        await session.loadIfStale([path]);XCTAssertEqual(reads,3)
        account = 2;await session.restore();XCTAssertTrue(session.reads.isEmpty)
        await session.loadIfStale([path]);XCTAssertEqual(session.resource(path).value["account"].integer,2)
        XCTAssertEqual(reads,4)
    }

    func testBuildingHistoryRefreshesUntilReadyAndStops() async throws {
        var reads = 0
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" { return (200,#"{"csrf":"test","user":{"id":1}}"#) }
            reads += 1
            return reads == 1 ? (200,#"{"ready":false,"state":"building","retryAfterMs":1000}"#) : (200,#"{"ready":true,"hits":[{"gap":12}]}"#)
        }
        let session = NativeSession(api:client());await session.restore()
        let path = "/combination/occurrences.json?key=test&limit=100"
        await session.loadWhenReady(path,maximumWait:5)
        XCTAssertEqual(reads,2);XCTAssertTrue(session.resource(path).value["ready"].flag)
        await session.loadWhenReady(path,maximumWait:5)
        XCTAssertEqual(reads,2,"Ready history must not restart polling on immediate return")
    }

    func testLeavingBuildingHistoryCancelsItsRetryLoop() async throws {
        var reads = 0
        StubProtocol.handler = { request in
            if request.url!.path == "/api/session" { return (200,#"{"csrf":"test","user":{"id":1}}"#) }
            reads += 1;return (200,#"{"ready":false,"state":"building","retryAfterMs":10000}"#)
        }
        let session = NativeSession(api:client());await session.restore()
        let path = "/combination/occurrences.json?key=test&limit=100"
        let work = Task { await session.loadWhenReady(path) }
        while session.resource(path).loadedAt == nil { await Task.yield() }
        work.cancel();await work.value
        XCTAssertEqual(reads,1)
    }
}
