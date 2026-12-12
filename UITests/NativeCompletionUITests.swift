import XCTest

final class NativeCompletionUITests:XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private func start(_ extra:[String] = [])->XCUIApplication {
        let app = XCUIApplication();app.launchArguments = ["--isolated-ui"]+extra;app.launch();return app
    }
    private func capture(_ app:XCUIApplication,_ name:String) {
        let a = XCTAttachment(screenshot:app.screenshot());a.name = name;a.lifetime = .keepAlways;add(a)
    }
    private func fill(_ app:XCUIApplication,_ id:String,_ value:String,secure:Bool = false,replace:Bool = false) {
        let field = secure ? app.secureTextFields[id] : app.textFields[id]
        XCTAssertTrue(field.waitForExistence(timeout:10));field.tap()
        if replace,let old = field.value as? String { field.typeText(String(repeating:XCUIKeyboardKey.delete.rawValue,count:old.count)) }
        field.typeText(value)
        if app.buttons["完成"].exists { app.buttons["完成"].tap() }
        else if app.keyboards.buttons["Done"].exists { app.keyboards.buttons["Done"].tap() }
    }
    private func tapVisible(_ app:XCUIApplication,_ button:XCUIElement) {
        for _ in 0..<16 {
            let dock = app.buttons["tab-home"]
            if button.isHittable && (!dock.exists || button.frame.maxY < dock.frame.minY) { button.tap();return }
            guard let scroll = app.scrollViews.allElementsBoundByIndex.last(where:{ $0.isHittable }) else { XCTFail("No visible scroll view");return }
            scroll.swipeUp()
        }
        XCTFail("Button must be visible above dock: \(button)")
    }
    func testProfileNotificationsAndDiagnostics() {
        let app = start(["--account-mutations"])
        XCTAssertTrue(app.buttons["tab-profile"].waitForExistence(timeout:15));app.buttons["tab-profile"].tap()
        app.buttons["profile-edit"].tap()
        fill(app,"profile-nickname","NativeU",replace:true)
        tapVisible(app,app.buttons["profile-save"])
        XCTAssertTrue(app.staticTexts["NativeU"].waitForExistence(timeout:10))
        app.buttons["profile-notifications"].tap()
        let toggle = app.switches["notify-pending"]
        XCTAssertTrue(toggle.waitForExistence(timeout:10));XCTAssertEqual(toggle.value as? String,"1");toggle.tap()
        let saved = XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@","0"),object:toggle)
        XCTAssertEqual(XCTWaiter.wait(for:[saved],timeout:10),.completed)
        capture(app,"native-notifications")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["profile-diagnostics"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","服务可访问")).firstMatch.waitForExistence(timeout:10));capture(app,"native-diagnostics")
        XCTAssertEqual(app.webViews.count,0)
    }
    func testTelegramLoginTwoStepAndAppearance() {
        let app = start(["--account-mutations","--telegram-login"])
        XCTAssertTrue(app.buttons["tab-profile"].waitForExistence(timeout:15));app.buttons["tab-profile"].tap()
        app.buttons.containing(.staticText,identifier:"账户连接").firstMatch.tap()
        XCTAssertTrue(app.buttons["telegram-connect"].waitForExistence(timeout:10));app.buttons["telegram-connect"].tap()
        XCTAssertTrue(app.buttons["telegram-qr"].waitForExistence(timeout:10));tapVisible(app,app.buttons["telegram-qr"])
        XCTAssertTrue(app.secureTextFields["telegram-password"].waitForExistence(timeout:12));capture(app,"native-telegram-two-step")
        fill(app,"telegram-password","fixture-password",secure:true);tapVisible(app,app.buttons["telegram-qr"])
        XCTAssertTrue(app.staticTexts["Telegram 已连接"].waitForExistence(timeout:10))
        app.navigationBars.buttons.firstMatch.tap();app.navigationBars.buttons.firstMatch.tap()
        tapVisible(app,app.buttons["profile-appearance"])
        app.segmentedControls["appearance-choice"].buttons["深色"].tap();capture(app,"native-appearance-dark")
        app.segmentedControls["appearance-choice"].buttons["浅色"].tap()
    }
    func testTelegramTargetSearchAddDeleteAndDisconnect() {
        let app = start(["--account-mutations"])
        XCTAssertTrue(app.buttons["tab-profile"].waitForExistence(timeout:15));app.buttons["tab-profile"].tap()
        app.buttons.containing(.staticText,identifier:"账户连接").firstMatch.tap()
        XCTAssertTrue(app.buttons["telegram-add"].waitForExistence(timeout:10));app.buttons["telegram-add"].tap()
        fill(app,"telegram-query","demo")
        tapVisible(app,app.buttons["telegram-search"])
        XCTAssertTrue(app.staticTexts["演示新窗口"].waitForExistence(timeout:10))
        tapVisible(app,app.buttons["telegram-target-save"])
        XCTAssertTrue(app.staticTexts["654321"].waitForExistence(timeout:10));capture(app,"native-telegram-targets")
        let newTarget = app.staticTexts["654321"]
        XCTAssertTrue(newTarget.exists)
        // Delete the added target through its own row rather than the first row.
        tapVisible(app,app.buttons["telegram-delete-654321"])
        app.sheets.buttons["删除窗口"].tap()
        let gone = XCTNSPredicateExpectation(predicate:NSPredicate(format:"exists == false"),object:newTarget)
        XCTAssertEqual(XCTWaiter.wait(for:[gone],timeout:10),.completed)
        tapVisible(app,app.buttons["telegram-disconnect"]);app.sheets.buttons["断开连接"].tap()
        XCTAssertTrue(app.buttons["telegram-connect"].waitForExistence(timeout:10))
    }
    func testRecordPagingFilterAndDetailReturn() {
        let app = start(["--ledger-pages"])
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout:15))
        app.buttons["open-records"].tap()
        XCTAssertTrue(app.buttons["record-100"].waitForExistence(timeout:10))
        let row = app.buttons["record-100"];let y = row.frame.minY;row.tap()
        XCTAssertTrue(app.scrollViews["native-record-detail"].waitForExistence(timeout:10));capture(app,"native-record-detail")
        app.navigationBars.buttons.firstMatch.tap();XCTAssertEqual(row.frame.minY,y,accuracy:3)
        tapVisible(app,app.buttons["records-next"])
        XCTAssertTrue(app.buttons["record-80"].waitForExistence(timeout:10))
        for _ in 0..<10 { if app.segmentedControls["records-filter"].isHittable { break };app.scrollViews["native-records"].swipeDown() }
        app.segmentedControls["records-filter"].buttons["待核对"].tap()
        XCTAssertTrue(app.buttons["record-100"].waitForExistence(timeout:10));XCTAssertFalse(app.buttons["record-99"].exists)
        capture(app,"native-records-filter")
    }
    func testDeleteTaskKeepsHistoricalRecords() {
        let app = start(["--task-mutations"])
        XCTAssertTrue(app.buttons["tab-tasks"].waitForExistence(timeout:15));app.buttons["tab-tasks"].tap()
        XCTAssertTrue(app.buttons["task-2"].waitForExistence(timeout:10));app.buttons["task-2"].tap()
        tapVisible(app,app.buttons["task-delete"]);capture(app,"native-task-delete-confirm")
        app.sheets.buttons["删除并保留历史记录"].tap()
        XCTAssertTrue(app.scrollViews["native-tasks"].waitForExistence(timeout:10));XCTAssertFalse(app.buttons["task-2"].exists)
        app.buttons["tab-home"].tap();app.buttons["open-records"].tap()
        XCTAssertTrue(app.buttons["record-6"].waitForExistence(timeout:10),"Deleting a task must preserve its history")
    }
    func testIsolatedLoginFailureSuccessLogoutAndRegistration() {
        let app = start(["--isolated-auth"])
        XCTAssertTrue(app.textFields["username"].waitForExistence(timeout:15))
        fill(app,"username","isolated");fill(app,"password","wrong-password",secure:true);fill(app,"captcha","2")
        app.buttons["login"].tap();XCTAssertTrue(app.staticTexts["login-error"].waitForExistence(timeout:10))
        fill(app,"password","test-password",secure:true,replace:true);fill(app,"captcha","2");app.buttons["login"].tap()
        XCTAssertTrue(app.buttons["tab-profile"].waitForExistence(timeout:10));app.buttons["tab-profile"].tap()
        tapVisible(app,app.buttons["退出登录"]);app.sheets.buttons["退出登录"].tap()
        XCTAssertTrue(app.textFields["username"].waitForExistence(timeout:10));app.buttons["open-register"].tap()
        fill(app,"register-username","nativeuser");fill(app,"register-password","test-password",secure:true)
        fill(app,"register-confirm","test-password",secure:true)
        fill(app,"register-invitation","demo-invitation");fill(app,"register-captcha","2")
        tapVisible(app,app.buttons["register-submit"])
        XCTAssertTrue(app.scrollViews["native-home"].waitForExistence(timeout:10));XCTAssertTrue(app.scrollViews["native-home"].isHittable,"Authentication must enter Home, not the previous account's tab");capture(app,"native-registered-home")
    }

    func testPasswordFailureThenSuccessInvalidatesSession() {
        let app = start(["--account-mutations"])
        XCTAssertTrue(app.buttons["tab-profile"].waitForExistence(timeout:15));app.buttons["tab-profile"].tap()
        app.buttons["profile-security"].tap();fill(app,"security-current","wrong-password",secure:true)
        tapVisible(app,app.buttons["security-submit"])
        fill(app,"security-password","new-password",secure:true);fill(app,"security-confirm","new-password",secure:true)
        capture(app,"native-security");tapVisible(app,app.buttons["security-submit"])
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","当前密码不正确")).firstMatch.waitForExistence(timeout:10))
        tapVisible(app,app.buttons["返回上一步"]);fill(app,"security-current","test-password",secure:true)
        tapVisible(app,app.buttons["security-submit"]);tapVisible(app,app.buttons["security-submit"])
        XCTAssertTrue(app.textFields["username"].waitForExistence(timeout:10),"Password change must clear private state and return to login")
    }

    func testAssetsCalendarInboxAndAnalysisChart() {
        let app = start(["--account-mutations"])
        XCTAssertTrue(app.buttons["tab-home"].waitForExistence(timeout:15));app.buttons["open-assets"].tap()
        XCTAssertTrue(app.staticTexts["余额趋势"].waitForExistence(timeout:10));capture(app,"native-assets-calendar")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@","E9")).firstMatch.exists,"Time axis must use dates rather than an epoch-to-zero numeric scale")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["消息中心"].tap()
        XCTAssertTrue(app.buttons["message-6"].waitForExistence(timeout:10));app.buttons["message-6"].tap()
        XCTAssertTrue(app.staticTexts["已读"].waitForExistence(timeout:10));capture(app,"native-message")
        app.navigationBars.buttons.firstMatch.tap();app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tab-analysis"].tap();XCTAssertTrue(app.buttons["condition-S0001"].waitForExistence(timeout:10));app.buttons["condition-S0001"].tap()
        XCTAssertTrue(app.staticTexts["历史间隔"].waitForExistence(timeout:10));app.scrollViews.allElementsBoundByIndex.last(where:{ $0.isHittable })?.swipeUp();capture(app,"native-analysis-history")
        XCTAssertEqual(app.webViews.count,0)
    }

    func testConditionPaginationKeepsSearchScope() {
        let app = start(["--paged-conditions"])
        XCTAssertTrue(app.buttons["tab-conditions"].waitForExistence(timeout:15));app.buttons["tab-conditions"].tap()
        XCTAssertTrue(app.buttons["condition-S0001"].waitForExistence(timeout:10))
        tapVisible(app,app.buttons["下一页"])
        // Page changes can retain the viewport; scroll to the top to inspect it.
        for _ in 0..<16 { if app.textFields["conditions-search"].isHittable { break };app.scrollViews["native-conditions"].swipeDown() }
        XCTAssertTrue(app.buttons["condition-S0026"].waitForExistence(timeout:10))
        let search = app.textFields["conditions-search"];search.tap();search.typeText("S0001")
        XCTAssertTrue(app.buttons["condition-S0001"].waitForExistence(timeout:10));XCTAssertFalse(app.buttons["condition-S0026"].exists)
    }

    func testSlowFirstEntryCachedTenSwitchesAndFailureKeepContent() {
        var app = start(["--slow-reads"])
        XCTAssertTrue(app.buttons["tab-tasks"].waitForExistence(timeout:15))
        app.buttons["tab-tasks"].tap()
        XCTAssertTrue(app.scrollViews["native-tasks"].exists)
        XCTAssertTrue(app.staticTexts["今日投注"].exists,"First loading must show the page structure rather than a blank screen")
        capture(app,"native-slow-task-loading")
        XCTAssertTrue(app.buttons["task-2"].waitForExistence(timeout:10))
        var measurements:[[String:Any]] = []
        for index in 0..<10 {
            let tab = index%2 == 0 ? "conditions" : "tasks"
            let began = Date();app.buttons["tab-"+tab].tap()
            let target = app.buttons[tab == "tasks" ? "task-2" : "condition-S0001"]
            XCTAssertTrue(target.waitForExistence(timeout:10))
            measurements.append(["switch":index+1,"page":tab,"tap_through_content_seconds":Date().timeIntervalSince(began)])
            XCTAssertTrue(app.scrollViews["native-"+tab].exists);XCTAssertEqual(app.webViews.count,0)
        }
        let attachment = XCTAttachment(data:try! JSONSerialization.data(withJSONObject:["environment":"native iOS simulator; XCTest tap/AX overhead included; all API reads deliberately impaired by 2s; not backend performance","measurements":measurements],options:.prettyPrinted),uniformTypeIdentifier:"public.json")
        attachment.name = "native-switch-measurements";attachment.lifetime = .keepAlways;add(attachment)
        capture(app,"native-slow-ten-switches");app.terminate()
        app = start(["--fail-refresh"])
        XCTAssertTrue(app.staticTexts["2 条异常"].waitForExistence(timeout:15));app.buttons["tab-tasks"].tap()
        XCTAssertTrue(app.descendants(matching:.any)["read-error"].waitForExistence(timeout:10));XCTAssertTrue(app.buttons["task-2"].exists)
        capture(app,"native-refresh-failure-keeps-content")
    }
}
