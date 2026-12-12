import XCTest

final class DisplayFixUITests:XCTestCase {
    func testHomeUsesAccountAvatarAndFullDrawExpression() throws {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui","--home-display-data"];app.launch()
        XCTAssertTrue(app.images["account-avatar-image"].waitForExistence(timeout:15))
        let expected = ["0","7","8","15"]
        for (index,value) in expected.enumerated() {
            let digit = app.staticTexts["draw-digit-\(index)"]
            XCTAssertTrue(digit.waitForExistence(timeout:10));XCTAssertEqual(digit.label,value)
        }
        let shot = XCTAttachment(screenshot:app.screenshot());shot.name = "native-2-0-fixed-home";shot.lifetime = .keepAlways;add(shot)
        app.buttons["tab-conditions"].tap()
        XCTAssertTrue(app.buttons["condition-S0001"].waitForExistence(timeout:10));app.buttons["condition-S0001"].tap()
        XCTAssertTrue(app.staticTexts["条件内容"].waitForExistence(timeout:10))
        XCTAssertTrue(app.staticTexts["B小双 和12 B1"].exists)
        let content = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@","→"))
        XCTAssertEqual(content.count,0)
        let detail = XCTAttachment(screenshot:app.screenshot());detail.name = "native-2-0-fixed-condition";detail.lifetime = .keepAlways;add(detail)
    }
}
