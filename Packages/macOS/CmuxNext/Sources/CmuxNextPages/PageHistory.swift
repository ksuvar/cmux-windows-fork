/// A page's own Back and Forward (plans/cmux-next/history.md 4.2b): the
/// sub-views one tab or top page moved through, like a browser tab's
/// history. Go Back and Go Forward (titlebar arrows, Opt-Cmd-, / Opt-Cmd-., mouse
/// buttons 4 and 5, a swipe) walk the shown page's history first and the
/// location trail after it (the app's LocationTrailService.navigate).
@MainActor
public protocol PageHistory: AnyObject {
    var canGoBack: Bool { get }
    var canGoForward: Bool { get }
    /// False when there is nothing older.
    @discardableResult func goBack() -> Bool
    /// False when there is nothing newer.
    @discardableResult func goForward() -> Bool
}

/// A view whose page has its own history for the window's Back and Forward now (a browser tab whose address field,
/// in the tab row beside them, leaves its own two buttons out); nil: the page keeps its own buttons.
@MainActor
public protocol PageHistoryProviding: AnyObject {
    var windowPageHistory: (any PageHistory)? { get }
}
