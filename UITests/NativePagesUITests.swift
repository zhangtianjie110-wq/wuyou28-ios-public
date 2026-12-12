import XCTest

final class NativePagesUITests:XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private func capture(_ app:XCUIApplication,_ name:String) {
        let shot = XCTAttachment(screenshot:app.screenshot());shot.name = name;shot.lifetime = .keepAlways;add(shot)
    }
    func testToolbarSortChangesConditionOrder() throws {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui","--sorting-data"];app.launch()
        XCTAssertTrue(app.buttons["tab-conditions"].waitForExistence(timeout:15));app.buttons["tab-conditions"].tap()
        XCTAssertTrue(app.buttons["condition-S0002"].waitForExistence(timeout:10))
        let sort = app.buttons["conditions-sort"]
        XCTAssertTrue(sort.isHittable)
        XCTAssertFalse(sort.frame.intersects(app.staticTexts["demo-label"].frame))
        XCTAssertLessThan(sort.frame.maxY,app.textFields["conditions-search"].frame.minY)
        sort.tap();capture(app,"native-conditions-sort")
        app.buttons["赔率高的靠前"].tap()
        // Wait on values read together; both cards may move on the next frame.
        let odds = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in app.buttons["condition-S0002"].frame.minY < app.buttons["condition-S0001"].frame.minY },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[odds],timeout:10),.completed)
        sort.tap();app.buttons["准确率高的靠前"].tap()
        let accuracy = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in app.buttons["condition-S0001"].frame.minY < app.buttons["condition-S0002"].frame.minY },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[accuracy],timeout:10),.completed)
        sort.tap();app.buttons["当前进度高的靠前"].tap()
        let progress = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in app.buttons["condition-S0002"].frame.minY < app.buttons["condition-S0001"].frame.minY },object:nil)
        XCTAssertEqual(XCTWaiter.wait(for:[progress],timeout:10),.completed)
    }
    func testTaskCreateEditAndConfirmedCapsuleControl() throws {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui","--task-mutations"];app.launch()
        XCTAssertTrue(app.buttons["tab-tasks"].waitForExistence(timeout:15));app.buttons["tab-tasks"].tap()
        let toggle = app.buttons["task-toggle-2"]
        XCTAssertTrue(toggle.waitForExistence(timeout:10));XCTAssertEqual(toggle.value as? String,"关")
        toggle.tap();capture(app,"native-task-confirmation");app.buttons["取消"].tap()
        XCTAssertEqual(toggle.value as? String,"关")
        toggle.tap();app.buttons["确认启动"].tap()
        let running = XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","开"),object:toggle)
        XCTAssertEqual(XCTWaiter.wait(for:[running],timeout:10),.completed)
        toggle.tap();app.sheets.buttons["停止任务"].tap()
        let paused = XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","关"),object:toggle)
        XCTAssertEqual(XCTWaiter.wait(for:[paused],timeout:10),.completed)
        app.buttons["task-create"].tap()
        XCTAssertTrue(app.scrollViews["native-task-editor"].waitForExistence(timeout:10))
        app.buttons["task-condition"].tap();app.buttons["S0003"].tap()
        capture(app,"native-task-editor")
        let name = app.textFields["task-name"];name.tap();name.typeText("NativeDemo");app.buttons["完成"].tap()
        let save = app.buttons["task-save"]
        let dockTop = app.buttons["tab-tasks"].frame.minY
        for _ in 0..<3 {
            if save.isHittable && save.frame.maxY < dockTop { break }
            app.scrollViews["native-task-editor"].swipeUp()
        }
        XCTAssertLessThan(save.frame.maxY,dockTop,"Save must be fully above the dock")
        capture(app,"native-task-editor-filled")
        XCTAssertTrue(save.isEnabled);save.tap()
        XCTAssertTrue(app.buttons["task-3"].waitForExistence(timeout:10))
        XCTAssertEqual(app.buttons["task-toggle-3"].value as? String,"关","Creating a task must never start it")
        app.buttons["task-3"].tap()
        XCTAssertTrue(app.scrollViews["native-task-detail"].waitForExistence(timeout:10))
        app.buttons["task-edit-3"].tap()
        XCTAssertTrue(app.scrollViews["native-task-editor"].waitForExistence(timeout:10))
        XCTAssertFalse(app.buttons["task-condition"].isEnabled)
        let amount = app.textFields["task-amount"];amount.tap();amount.typeText(XCUIKeyboardKey.delete.rawValue+"12");app.buttons["完成"].tap()
        let editName = app.textFields["task-name"];editName.tap();editName.typeText(String(repeating:XCUIKeyboardKey.delete.rawValue,count:10)+"NativeEdited");app.buttons["完成"].tap()
        if !save.isHittable { app.scrollViews["native-task-editor"].swipeUp() };save.tap()
        XCTAssertTrue(app.scrollViews["native-task-detail"].waitForExistence(timeout:10))
        XCTAssertTrue(app.navigationBars["NativeEdited"].waitForExistence(timeout:10),"Detail title must update after editing")
        XCTAssertTrue(app.staticTexts["12.00 元"].exists)
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(app.buttons["task-3"].waitForExistence(timeout:10))
        XCTAssertTrue(app.buttons["task-3"].staticTexts["12.00 元"].exists)
        capture(app,"native-task-created")
    }
    func testFiveNativePagesAndDetailReturn() throws {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui"];app.launch()
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout:15))
        XCTAssertEqual(app.webViews.count,0,"Native client must not embed a web document")
        let title = app.staticTexts["page-title-home"]
        XCTAssertTrue(title.exists)
        XCTAssertLessThan(title.frame.maxY,app.navigationBars.firstMatch.frame.maxY-3,"Home title must leave space above divider")
        for tab in ["home","conditions","analysis","tasks","profile"] {
            app.buttons["tab-"+tab].tap()
            XCTAssertTrue(app.descendants(matching:.any)["native-"+tab].waitForExistence(timeout:10))
            let screenshot = XCTAttachment(screenshot:app.screenshot());screenshot.name = "native-"+tab;screenshot.lifetime = .keepAlways;add(screenshot)
            XCTAssertEqual(app.webViews.count,0)
        }
        app.buttons["tab-tasks"].tap()
        XCTAssertTrue(app.buttons["task-2"].waitForExistence(timeout:10))
        app.buttons["task-2"].tap()
        XCTAssertTrue(app.descendants(matching:.any)["native-task-detail"].waitForExistence(timeout:10))
        app.navigationBars.buttons.element(boundBy:0).tap()
        XCTAssertTrue(app.descendants(matching:.any)["native-tasks"].waitForExistence(timeout:10))
    }
    func testTaskScrollSurvivesDetailAndTenTabSwitches() throws {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui","--extended-lists"];app.launch()
        XCTAssertTrue(app.buttons["tab-tasks"].waitForExistence(timeout:15));app.buttons["tab-tasks"].tap()
        let list = app.scrollViews["native-tasks"],target = app.buttons["task-2"]
        XCTAssertTrue(app.buttons["task-100"].waitForExistence(timeout:10))
        let dockY = app.buttons["tab-tasks"].frame.minY
        var swipes = 0
        while (!target.isHittable || target.frame.maxY > dockY || target.frame.minY < 110) && swipes < 30 {
            list.swipeUp();swipes += 1
        }
        XCTAssertTrue(target.isHittable,"Long fixture list must reach the real task fixture")
        XCTAssertGreaterThan(swipes,0)
        for _ in 0..<3 {
            let y = target.frame.minY
            target.tap();XCTAssertTrue(app.scrollViews["native-task-detail"].waitForExistence(timeout:10))
            app.navigationBars.buttons.element(boundBy:0).tap()
            XCTAssertTrue(target.waitForExistence(timeout:5));XCTAssertTrue(target.isHittable)
            XCTAssertEqual(target.frame.minY,y,accuracy:3,"Detail return must retain list offset")
        }
        for _ in 0..<5 {
            app.buttons["tab-home"].tap();XCTAssertTrue(app.scrollViews["native-home"].exists)
            app.buttons["tab-tasks"].tap();XCTAssertTrue(target.isHittable)
        }
        let shot = XCTAttachment(screenshot:app.screenshot());shot.name = "native-scroll-return";shot.lifetime = .keepAlways;add(shot)
    }
    func testSearchAndFilterUseDifferentData() throws {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui"];app.launch()
        XCTAssertTrue(app.buttons["tab-conditions"].waitForExistence(timeout:15));app.buttons["tab-conditions"].tap()
        XCTAssertTrue(app.buttons["condition-S0002"].waitForExistence(timeout:10))
        let search = app.textFields["conditions-search"];search.tap();search.typeText("S0001")
        XCTAssertTrue(app.buttons["condition-S0001"].waitForExistence(timeout:10))
        let removed = XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:app.buttons["condition-S0002"])
        XCTAssertEqual(XCTWaiter.wait(for:[removed],timeout:10),.completed)
        app.buttons["清除搜索"].tap()
        XCTAssertTrue(app.buttons["condition-S0002"].waitForExistence(timeout:10))
        app.buttons["filter-favorites"].tap()
        XCTAssertTrue(app.buttons["condition-S0001"].waitForExistence(timeout:10))
    }
    func testNativeLoginAndKeyboardFocus() throws {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui","--isolated-login"];app.launch()
        let username = app.textFields["username"]
        XCTAssertTrue(username.waitForExistence(timeout:15))
        let before = XCTAttachment(screenshot:app.screenshot());before.name = "native-login";before.lifetime = .keepAlways;add(before)
        username.tap();username.typeText("isolated")
        XCTAssertTrue(username.isHittable)
        XCTAssertEqual(app.webViews.count,0)
        let shot = XCTAttachment(screenshot:app.screenshot());shot.name = "native-login-focus";shot.lifetime = .keepAlways;add(shot)
    }
}
