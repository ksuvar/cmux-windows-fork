public import AppKit
public import CmuxNextDesignTokens

/// Where a pane draws the browser's address field (prototype, Lucas 2026-12-03: "implement this and see how it looks,
/// ideally with a feature flag within the app"). Debug Settings > Tabs switches it live.
public nonisolated enum OmnibarPlacement: String, Sendable, CaseIterable, TunableChoice {
    /// Its own row under the tabs, on a New Tab page and on a browser tab (what shipped).
    case toolbar
    /// In the tab row on a New Tab page; a browser tab keeps its own row, and the field moves between the two.
    case newTab
    /// In the tab row on every tab.
    case everywhere

    public var tunableTitle: String {
        switch self {
        case .toolbar: "Own row under the tabs (shipped)"
        case .newTab: "Tab row on the New Tab page only"
        case .everywhere: "Tab row on every tab"
        }
    }

    public static let tunable = Tunable<OmnibarPlacement>.choice(
        "chrome.omnibarPlacement", .tabs, "Address field placement",
        help: "Where the browser's address field sits: its own row under the tabs, or a compact field at the start of the tab row that grows by one tab when it has the keyboard.",
        default: .toolbar, code: "OmnibarPlacement.tunable")

    /// The placement in effect now (Observation-tracked).
    public static var current: OmnibarPlacement { tunable.value }
}
