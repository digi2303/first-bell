import XCTest

@MainActor
final class SetupTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: String..., language: String = "en") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--plain", "-AppleLanguages", "(\(language))", "-ApplePersistenceIgnoreState", "YES"] + arguments
        app.launch()
        return app
    }

    private func value(of step: String, in app: XCUIApplication) -> String? {
        app.buttons["step-\(step)"].value as? String
    }

    private func waitForDone(_ step: String, in app: XCUIApplication) {
        let done = expectation(for: NSPredicate(format: "value == 'Done'"), evaluatedWith: app.buttons["step-\(step)"])
        wait(for: [done], timeout: 10)
    }

    func testConnectingMailBuildsTheFirstBrief() {
        let app = launch("--setup")
        XCTAssertTrue(app.staticTexts["Welcome to First Bell"].waitForExistence(timeout: 10))
        app.buttons["setup-next"].click()
        XCTAssertTrue(app.buttons["Connect Mail"].waitForExistence(timeout: 5))
        XCTAssertEqual(value(of: "mail", in: app), "Not done yet")
        app.buttons["Connect Mail"].click()
        waitForDone("mail", in: app)
        app.buttons["setup-next"].click()
        waitForDone("firstBrief", in: app)
        XCTAssertTrue(app.staticTexts["Laura Bennett"].exists)
        app.buttons["setup-next"].click()
        XCTAssertTrue(app.buttons["setup-finish"].waitForExistence(timeout: 5))
        app.buttons["setup-finish"].click()
        XCTAssertTrue(app.staticTexts["Lab report"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["setup-finish"].exists)
    }

    func testSkippingEverythingLeavesStepsOpen() {
        let app = launch("--setup")
        XCTAssertTrue(app.staticTexts["Welcome to First Bell"].waitForExistence(timeout: 10))
        for _ in 0..<3 { app.buttons["setup-next"].click() }
        XCTAssertTrue(app.buttons["setup-finish"].waitForExistence(timeout: 5))
        for step in ["mail", "firstBrief", "extras"] { XCTAssertEqual(value(of: step, in: app), "Not done yet") }
        app.buttons["step-firstBrief"].click()
        XCTAssertTrue(app.staticTexts["Connect your mail first, and your brief will show up here."].waitForExistence(timeout: 5))
    }

    func testRefusedPermissionOffersSystemSettings() {
        let app = launch("--setup", "--denied")
        XCTAssertTrue(app.staticTexts["Welcome to First Bell"].waitForExistence(timeout: 10))
        app.buttons["setup-next"].click()
        app.buttons["Connect Mail"].click()
        XCTAssertTrue(app.buttons["Open System Settings"].waitForExistence(timeout: 10))
        XCTAssertEqual(value(of: "mail", in: app), "Not done yet")
        XCTAssertTrue(app.buttons["setup-next"].isEnabled)
    }

    func testCheckMySetupShowsEveryPart() {
        let app = launch("--help-window")
        XCTAssertTrue(app.buttons["check-now"].waitForExistence(timeout: 10))
        app.buttons["check-now"].click()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "value CONTAINS 'First Bell can read your mail.' OR label CONTAINS 'First Bell can read your mail.'")).firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Check again"].waitForExistence(timeout: 5))
    }

    func testCheckWorksWhileMailIsBeingRead() {
        let app = launch("--help-window", "--slow")
        XCTAssertTrue(app.buttons["check-now"].waitForExistence(timeout: 10))
        app.buttons["check-now"].click()
        XCTAssertTrue(app.buttons["Check again"].waitForExistence(timeout: 25))
    }

    func testDeletingEverythingStartsSetupAgain() {
        let app = launch("--settings")
        XCTAssertTrue(app.buttons["Privacy"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Privacy"].firstMatch.click()
        app.buttons["Delete\u{2026}"].firstMatch.click()
        let confirm = app.sheets.buttons["Delete everything"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()
        XCTAssertTrue(app.staticTexts["Welcome to First Bell"].waitForExistence(timeout: 10))
        XCTAssertEqual(value(of: "mail", in: app), "Not done yet")
        XCTAssertEqual(value(of: "firstBrief", in: app), "Not done yet")
    }

    func testAllSettingsTabsAreReachable() {
        for (language, tabs) in [
            ("en", ["General", "Mail", "Important mail", "Briefs", "Privacy", "About"]),
            ("tr", ["Genel", "Mail", "\u{00D6}nemli mailler", "\u{00D6}zetler", "Gizlilik", "Hakk\u{0131}nda"])
        ] {
            let app = launch("--settings", language: language)
            XCTAssertTrue(app.buttons[tabs[0]].firstMatch.waitForExistence(timeout: 10))
            for tab in tabs {
                let button = app.buttons[tab].firstMatch
                XCTAssertTrue(button.exists, "\(tab) is missing")
                XCTAssertTrue(app.windows.firstMatch.frame.contains(button.frame), "\(tab) is cut off")
                button.click()
                XCTAssertTrue(app.windows[tab].waitForExistence(timeout: 5), "\(tab) does not open")
                let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
                picture.name = "settings-\(language)-\(tab)"
                picture.lifetime = .keepAlways
                add(picture)
            }
            app.terminate()
        }
    }

    func testTeacherModeHidesTheTeacherList() {
        let hint = "To add a teacher, choose \u{201C}This is a teacher\u{201D} from the menu next to one of their mails."
        let app = launch("--settings")
        let rules = app.buttons["Important mail"].firstMatch
        XCTAssertTrue(rules.waitForExistence(timeout: 10))
        rules.click()
        XCTAssertTrue(app.staticTexts[hint].waitForExistence(timeout: 5))
        app.buttons["General"].firstMatch.click()
        let mode = app.popUpButtons["role"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        mode.click()
        app.menuItems["Teacher"].firstMatch.click()
        rules.click()
        XCTAssertTrue(app.staticTexts["Your rules"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[hint].waitForNonExistence(timeout: 5))
    }

    func testWindowsPassTheAccessibilityAudit() throws {
        continueAfterFailure = true
        for (window, ready) in [("--setup", "setup-next"), ("--help-window", "check-now"), ("--settings", "Privacy"), ("--history", "Help"), ("--deadlines", "Add deadline")] {
            let app = launch(window, "--own-deadline")
            XCTAssertTrue(app.buttons[ready].firstMatch.waitForExistence(timeout: 10), window)
            if window == "--deadlines" {
                for title in ["Math worksheet", "Laura Bennett", "Google Classroom", "Return the library book"] {
                    XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 10), title)
                }
            }
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.98)).hover()
            var findings: Set<String> = []
            let drawnByTheSystem: Set<XCUIElement.ElementType> = [.group, .other, .popUpButton]
            let systemTitles = ["First Bell Help", "Privacy", "Important mail", "Today", "History", "Deadlines"]
            try app.performAccessibilityAudit { issue in
                guard let element = issue.element else { return true }
                let text = element.value as? String ?? element.label
                if element.elementType == .menuButton, element.title.hasPrefix("Actions for") { return true }
                if !drawnByTheSystem.contains(element.elementType), !systemTitles.contains(text) {
                    findings.insert("\(issue.compactDescription): \(text)")
                }
                return true
            }
            XCTAssertEqual(findings.sorted(), [], window)
            app.terminate()
        }
    }

    func testWeeklyRecapOpensInHistory() {
        let app = launch("--history", language: "tr")
        let recap = briefTitle("Haftal\u{0131}k \u{00F6}zet", in: app)
        XCTAssertTrue(recap.waitForExistence(timeout: 10))
        recap.click()
        XCTAssertTrue(app.staticTexts["Bu haftan\u{0131}n \u{00F6}nemli mailleri"].waitForExistence(timeout: 5))
        let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picture.name = "recap"
        picture.lifetime = .keepAlways
        add(picture)
    }

    private func briefTitle(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.disclosureTriangles.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    private func choose(_ item: String, for title: String, in app: XCUIApplication) {
        let menu = app.menuButtons.matching(NSPredicate(format: "title == %@", "Actions for \(title)")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.click()
        app.menuItems[item].firstMatch.click()
    }

    func testAddingChangingAndDeletingAnOwnDeadline() {
        let app = launch("--deadlines", "--empty")
        let add = app.toolbars.buttons["Add deadline"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.click()
        let title = app.textFields["deadline-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["deadline-save"].isEnabled)
        title.click()
        title.typeText("Art poster")
        let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picture.name = "deadline-form"
        picture.lifetime = .keepAlways
        self.add(picture)
        app.buttons["deadline-save"].click()
        XCTAssertTrue(app.staticTexts["Art poster"].waitForExistence(timeout: 5))
        choose("Edit\u{2026}", for: "Art poster", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.click()
        title.typeKey("a", modifierFlags: .command)
        title.typeText("Geography essay")
        app.buttons["deadline-save"].click()
        XCTAssertTrue(app.staticTexts["Geography essay"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Art poster"].exists)
        app.descendants(matching: .any)["Mark as done"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Completed"].waitForExistence(timeout: 5))
        choose("Delete\u{2026}", for: "Geography essay", in: app)
        XCTAssertTrue(app.buttons["deadline-delete"].waitForExistence(timeout: 5))
        app.buttons["deadline-delete"].click()
        XCTAssertTrue(app.staticTexts["Geography essay"].waitForNonExistence(timeout: 5))
    }

    func testMailOpensWithOneClickOnItsText() {
        let app = launch("--deadlines", "--openable")
        let subject = app.staticTexts["Lab report"].firstMatch
        XCTAssertTrue(subject.waitForExistence(timeout: 10))
        let open = app.buttons.matching(NSPredicate(format: "label == 'Open in Mail'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertTrue(open.isHittable)
        XCTAssertTrue(open.frame.contains(subject.frame))
        app.descendants(matching: .any)["Mark as done"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Completed"].waitForExistence(timeout: 5))
    }

    func testRightClickShowsTheActionsOfAMail() {
        let app = launch("--today")
        let subject = app.staticTexts["Lab report"].firstMatch
        XCTAssertTrue(subject.waitForExistence(timeout: 10))
        subject.rightClick()
        let notImportant = app.menuItems["Not important\u{2026}"].firstMatch
        XCTAssertTrue(notImportant.waitForExistence(timeout: 5))
        notImportant.click()
        XCTAssertTrue(app.radioButtons["Only this mail"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Cancel"].firstMatch.click()
        XCTAssertTrue(app.radioButtons["Only this mail"].firstMatch.waitForNonExistence(timeout: 5))
    }

    func testDoneMailLeavesTheListAndCanComeBack() {
        let app = launch("--today")
        let markAll = app.descendants(matching: .any)["Mark all as done"].firstMatch
        XCTAssertTrue(markAll.waitForExistence(timeout: 10))
        let completed = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Completed'")).firstMatch
        XCTAssertFalse(completed.exists)
        markAll.click()
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
        XCTAssertTrue(markAll.waitForNonExistence(timeout: 5))
        completed.click()
        let back = app.descendants(matching: .any)["Mark as not done"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picture.name = "completed"
        picture.lifetime = .keepAlways
        add(picture)
        let ticked = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Mark as not done'"))
        let before = ticked.count
        back.click()
        expectation(for: NSPredicate { _, _ in ticked.count < before }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
    }

    func testClosedMailKeepsTheListAndIsNotOpened() {
        let app = launch("--today", "--mail-closed")
        XCTAssertTrue(app.buttons["Get new mail"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Important mail"].exists)
        app.buttons["Get new mail"].click()
        XCTAssertTrue(app.buttons["Get new mail"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Important mail"].exists)
    }

    func testSettingsAndHelpAreInTheMainWindow() {
        let app = launch("--deadlines")
        let settings = app.buttons["Settings\u{2026}"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.click()
        XCTAssertTrue(app.buttons["Privacy"].firstMatch.waitForExistence(timeout: 5))
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.buttons["Privacy"].firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["Help"].firstMatch.click()
        XCTAssertTrue(app.buttons["check-now"].waitForExistence(timeout: 5))
    }

    func testSearchFindsMailInOldBriefs() {
        let app = launch("--history")
        let recap = briefTitle("Weekly recap", in: app)
        XCTAssertTrue(recap.waitForExistence(timeout: 10))
        app.typeKey("f", modifierFlags: .command)
        app.typeText("bennett")
        XCTAssertTrue(app.staticTexts["Laura Bennett"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(recap.waitForNonExistence(timeout: 5))
        let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picture.name = "search"
        picture.lifetime = .keepAlways
        add(picture)
        app.typeText(" zzz")
        XCTAssertTrue(app.staticTexts["Laura Bennett"].firstMatch.waitForNonExistence(timeout: 5))
    }
}
