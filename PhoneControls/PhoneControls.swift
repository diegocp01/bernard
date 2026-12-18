import XCTest

/// Only runs during an explicit Xcode test. No network listener or background service.
@MainActor
final class PhoneControls: XCTestCase {
    #if targetEnvironment(simulator)
    func testReviewedHandoff() throws {
        let bernard = XCUIApplication()
        bernard.launchArguments = ["--bernard-controls"]
        bernard.launch()
        let example = bernard.buttons["runner.example"]
        XCTAssertTrue(example.waitForExistence(timeout: 10))
        example.tap()
        let approved = bernard.buttons["bernard.approved"]
        XCTAssertFalse(approved.exists)
        bernard.buttons["Cancel"].tap()
        XCTAssertFalse(approved.exists)
        example.tap()
        bernard.buttons["review.approve"].tap()
        XCTAssertTrue(approved.waitForExistence(timeout: 3))
        let value = try XCTUnwrap(approved.value as? String)
        let command = try XCTUnwrap(RunnerRequest.read(value))
        XCTAssertEqual(command.action, PhoneAction(kind: .open, value: "Settings"))
        approved.tap()
        XCTAssertTrue(approved.waitForNonExistence(timeout: 2))
        try execute(command.action)
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.Preferences").wait(for: .runningForeground, timeout: 3))
        bernard.activate()
        XCTAssertFalse(approved.exists)
    }
    #endif

    func testControlSession() throws {
        let bernard = XCUIApplication()
        bernard.launchArguments = ["--bernard-controls"]
        bernard.launch()
        let deadline = Date().addingTimeInterval(300)
        var handled = Set<UUID>()
        let request = bernard.buttons["bernard.approved"]
        while Date() < deadline {
            guard bernard.state != .notRunning else { break }
            guard bernard.state == .runningForeground, request.waitForExistence(timeout: 1),
                  let value = request.value as? String, let command = RunnerRequest.read(value),
                  handled.insert(command.id).inserted, request.isHittable else {
                RunLoop.current.run(until: Date().addingTimeInterval(0.35))
                continue
            }
            // Acknowledge the single-use request before leaving Bernard.
            guard request.value as? String == value else { continue }
            request.tap()
            guard request.waitForNonExistence(timeout: 2) else { continue }
            try execute(command.action)
        }
    }

    private func execute(_ action: PhoneAction) throws {
        guard action.valid, let destination = action.destination else { return }
        let target = XCUIApplication(bundleIdentifier: destination.bundle)
        target.activate()
        guard target.wait(for: .runningForeground, timeout: 4) else { return XCTFail("App did not open") }
        switch action.kind {
        case .open: break
        case .scroll:
            if action.value.hasSuffix(" down") { target.swipeUp() } else { target.swipeDown() }
        case .settings:
            let field = target.searchFields.firstMatch
            if !field.waitForExistence(timeout: 1) || !field.isHittable {
                let search = target.buttons["Search"].firstMatch
                if search.exists && search.isHittable { search.tap() }
                else { target.swipeDown() }
            }
            guard field.waitForExistence(timeout: 2), field.isHittable else {
                return XCTFail("Open the main Settings screen first")
            }
            field.tap()
            let clear = field.buttons.firstMatch
            if clear.exists && clear.isHittable { clear.tap() }
            guard target.state == .runningForeground, field.isHittable else { return }
            field.typeText(action.value)
        case .calculate:
            let symbols: [Character: [String]] = [
                "*": ["Multiply", "×"], "/": ["Divide", "÷"], "+": ["Add", "Plus", "+"],
                "-": ["Subtract", "Minus", "−"], "=": ["Equals", "="]
            ]
            try press(["All Clear", "AC", "Clear", "C"], in: target)
            for key in action.value + "=" {
                try press(symbols[key] ?? [String(key)], in: target)
            }
        default: break
        }
    }

    private func press(_ labels: [String], in app: XCUIApplication) throws {
        let predicate = NSPredicate(format: "label IN %@ OR identifier IN %@", labels, labels)
        let button = app.buttons.matching(predicate).firstMatch
        guard app.state == .runningForeground, button.waitForExistence(timeout: 1),
              button.isHittable else { return try XCTSkipIf(true, "Calculator key unavailable") }
        button.tap()
    }
}
