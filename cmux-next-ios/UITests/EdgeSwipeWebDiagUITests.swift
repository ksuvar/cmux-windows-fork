import XCTest

/// Diagnostic only (never merged): why WebKit's own edge swipe through a page's history does not
/// go back in a workspace's browser tab.
final class EdgeSwipeWebDiagUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    static func page(_ mode: String) -> String {
        let push = mode == "push"
        let html = """
        <html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>Edge swipe</title>\
        <style>body{font:20px -apple-system;padding:110px 24px 0;margin:0}</style>\
        <script>function show(){var two=\(push ? "history.state=='two'" : "location.hash=='#two'");document.getElementById('h').textContent=two?'Page two':'Page one';\
        document.getElementById('a').style.display=two?'none':'block';}window.onhashchange=show;window.onpopstate=show;\
        function go(e){\(push ? "e.preventDefault();history.pushState('two','','#two');show();" : "")}</script></head>\
        <body onload="show()"><h1 id="h">Page one</h1><a id="a" href="#two" onclick="go(event)">Go to page two</a></body></html>
        """
        return "data:text/html;charset=utf-8," + (html.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
    }

    @MainActor
    func launch(_ url: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["CMUX_MOBILE_MOCK_AUTH"] = "1"
        app.launchEnvironment["CMUX_MOBILE_DEMO_BROWSER_URL"] = url
        app.launchArguments += ["-cmuxMobile.setupComplete", "YES", "-cmux-mobile-demo", "ws-browser-idle", "-cmux-edge-probe",
                                "-cmux-mobile-no-restore", "-cmuxMobile.settings.appearance", "light"]
        app.launch()
        return app
    }

    func line(_ s: String) {
        print("EDGE_DIAG \(s)")
        let a = XCTAttachment(string: s); a.name = "diag-line"; a.lifetime = .keepAlways; add(a)
    }

    @MainActor func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = "diag-\(name)"; a.lifetime = .keepAlways; add(a)
    }

    @MainActor func pause(_ s: TimeInterval) { _ = XCTWaiter.wait(for: [XCTestExpectation(description: "p")], timeout: s) }

    @MainActor func probe(_ app: XCUIApplication) -> String {
        (app.descendants(matching: .any)["edge.probe"].value as? String) ?? "-"
    }

    @MainActor func swipe(_ app: XCUIApplication, velocity: XCUIGestureVelocity, hold: TimeInterval) {
        let o = app.coordinate(withNormalizedOffset: .zero)
        let w = app.windows.firstMatch.frame.width, y = app.windows.firstMatch.frame.height * 0.45
        o.withOffset(CGVector(dx: 1, dy: y)).press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: w * 0.9, dy: y)),
                                                   withVelocity: velocity, thenHoldForDuration: hold)
    }

    @MainActor func makeHistory(_ app: XCUIApplication) -> Bool {
        _ = app.staticTexts["Page one"].waitForExistence(timeout: 30)
        pause(2)
        let link = app.links["Go to page two"]
        if link.waitForExistence(timeout: 10) { link.tap() }
        let two = app.staticTexts["Page two"].waitForExistence(timeout: 5)
        pause(1)
        return two
    }

    @MainActor func result(_ app: XCUIApplication) -> String {
        "one=\(app.staticTexts["Page one"].exists) two=\(app.staticTexts["Page two"].exists) list=\(app.navigationBars["Workspaces"].exists)"
    }

    @MainActor func testA_backButton() {
        for mode in ["hash", "push"] {
            let app = launch(Self.page(mode))
            let made = makeHistory(app)
            let back = app.buttons["Page Back"].firstMatch
            let found = back.waitForExistence(timeout: 5)
            if found { back.tap() }
            pause(2)
            line("A mode=\(mode) made=\(made) backButton=\(found) after: \(result(app)) probe=\(probe(app))")
            shot(app, "A-\(mode)")
            app.terminate()
        }
    }

    @MainActor func testB_swipeVariants() {
        for (mode, velocity, hold, tag) in [("hash", XCUIGestureVelocity.fast, 0.0, "fast"), ("hash", XCUIGestureVelocity.default, 0.0, "default"),
                                             ("hash", XCUIGestureVelocity.slow, 0.3, "slow-hold"), ("push", XCUIGestureVelocity.fast, 0.0, "push-fast")] {
            let app = launch(Self.page(mode))
            let made = makeHistory(app)
            let before = probe(app)
            swipe(app, velocity: velocity, hold: hold)
            for i in 0..<6 { pause(0.25); shot(app, "B-\(tag)-\(i)") }
            pause(1)
            line("B \(tag) made=\(made) after: \(result(app)) probeBefore=\(before) probeAfter=\(probe(app))")
            app.terminate()
        }
    }

    @MainActor func testC_realSite() {
        let app = launch("https://example.com/")
        let loaded = app.staticTexts["Example Domain"].waitForExistence(timeout: 30)
        pause(2)
        let link = app.links.firstMatch
        if link.waitForExistence(timeout: 5) { link.tap() }
        pause(6)
        let away = !app.staticTexts["Example Domain"].exists
        shot(app, "C-away")
        swipe(app, velocity: .fast, hold: 0)
        for i in 0..<6 { pause(0.3); shot(app, "C-\(i)") }
        pause(3)
        line("C loaded=\(loaded) away=\(away) backOnExample=\(app.staticTexts["Example Domain"].exists) list=\(app.navigationBars["Workspaces"].exists) probe=\(probe(app))")
        app.terminate()
    }
}
