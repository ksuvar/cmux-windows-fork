public import CmuxNextPages

/// A browser tab's own history for the window's Back and Forward (history.md 4.2b: the shown page's history first, then
/// the location trail). The tab's chrome gives it only while its address field, in the tab row beside the window's two
/// buttons, leaves its own two out (``BrowserTabRowField/defersHistory``): one Back and one Forward on screen.
@MainActor
final class BrowserTabPageHistory: PageHistory {
    private let tab: any BrowserTab

    init(tab: any BrowserTab) { self.tab = tab }

    var canGoBack: Bool { tab.state.canGoBack }
    var canGoForward: Bool { tab.state.canGoForward }

    func goBack() -> Bool {
        guard canGoBack else { return false }
        tab.goBack()
        return true
    }

    func goForward() -> Bool {
        guard canGoForward else { return false }
        tab.goForward()
        return true
    }
}

extension BrowserChromeView: PageHistoryProviding {
    public var windowPageHistory: (any PageHistory)? { hosted.rowField.defersHistory ? BrowserTabPageHistory(tab: tab) : nil }

    /// Called when ``windowPageHistory`` comes, goes, or can go somewhere else: the window's buttons read it again.
    public var onWindowHistoryChange: (() -> Void)? {
        get { hosted.rowField.onWindowHistoryChange }
        set { hosted.rowField.onWindowHistoryChange = newValue }
    }
}
