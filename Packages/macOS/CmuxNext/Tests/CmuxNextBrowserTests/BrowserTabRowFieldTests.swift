import AppKit
@testable import CmuxNextBrowser
import CmuxNextDesign
import CmuxNextTestSupport
import Testing

/// A browser chrome's address field in the pane's tab row (``BrowserTabRowField``, `OmnibarPlacement`): the field
/// starts where the first tab did, is one and a half tabs wide with the navigation buttons, grows by one tab with the
/// keyboard, and stays in its own row where the tab row has no room for it and two whole tabs.
@MainActor @Suite(.serialized, .closesItsWindows) struct BrowserTabRowFieldTests {
    static func placement(_ value: OmnibarPlacement?) {
        TunableStore.shared.activate(file: nil)
        TunableStore.shared.register([OmnibarPlacement.tunable.descriptor])
        TunableStore.shared.set(OmnibarPlacement.tunable.key, value.map { TunableValue.choice($0.rawValue) })
    }

    static func offer(width: CGFloat = 1000, leading: CGFloat = 5, dims: Bool = false, windowNavigates: Bool = false) -> PaneTabRowFieldOffer {
        PaneTabRowFieldOffer(height: 41, tabTop: 5.5, tabHeight: Metrics.tabHeight, leading: leading, tabInset: 5, width: width,
                             trailingInset: 60, gap: 6, dims: dims, windowNavigates: windowNavigates)
    }

    /// The pane that offers its row.
    static let pane = NSObject()

    static var block: CGFloat { (Metrics.tabMaxWidth * 1.5).rounded(.down) }

    /// A chrome in a 1000 pt window, laid out once so its toolbar buttons have their width, without the keyboard.
    static func chrome(navigation: Bool, newTabRow: Bool = false) -> (BrowserChromeView, NSWindow) {
        let (chrome, window) = BrowserNavigationRowTests.chrome(navigation: navigation)
        window.makeFirstResponder(nil) // a window on screen gives its field the keyboard, and a field with it is open in the row
        chrome.hosted.rowField.isNewTabRow = newTabRow
        return (chrome, window)
    }

    @Test func theFieldStartsWhereTheFirstTabDidOneAndAHalfTabsWide() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: false)
        defer { window.close() }
        let field = chrome.hosted.rowField
        let take = try #require(field.takeTabRowField(Self.offer(), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        #expect(field.inRow && BrowserTabRowField.isInTabRow(chrome.addressBar))
        #expect(chrome.toolbarRowHeight == 41, "the chrome's row is the tab row")
        #expect(chrome.addressBar.frame.minX == 5 && chrome.addressBar.frame.width == Self.block)
        #expect(take.lead == 5 + Self.block + 6 - 5, "the strip starts so its first tab is one gap after the field")
        #expect(chrome.addressBar.pill.tabFillShare == 1, "the selected tab's fill")
        let trail = try #require(field.takeTabRowField(Self.offer(), from: Self.pane)?.trail)
        #expect(trail > 0 && chrome.toolbarButtons.frame.maxX == chrome.toolbar.bounds.maxX - 60 - OmnibarStyle.buttonSpacing(scale: window.backingScaleFactor),
                "the toolbar buttons end before the pane's own, and the tabs end before them")
    }

    @Test func aBrowserTabsFieldHoldsItsNavigationButtonsInsideItsFill() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: true)
        defer { window.close() }
        let (rest, restWindow) = Self.chrome(navigation: true)
        defer { restWindow.close() }
        let field = chrome.hosted.rowField
        _ = try #require(field.takeTabRowField(Self.offer(), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        let (bar, group) = (chrome.addressBar, chrome.navigationGroup)
        #expect(bar.frame.minX == 5 && bar.frame.width == Self.block, "the field is the whole block, as on a New Tab page")
        #expect(group.frame.minX == 5 + OmnibarStyle.badgesTrailingInset, "as far from the field's start as the star from its end")
        #expect(bar.frame.contains(group.frame), "one filled shape: the page's own buttons")
        let subviews = chrome.toolbar.subviews
        #expect(try #require(subviews.firstIndex(of: group)) > #require(subviews.firstIndex(of: bar)), "over the fill, so the buttons take their clicks")
        #expect(chrome.backButton.frame.width == OmnibarStyle.starPlateSize && chrome.reloadButton.frame.height == OmnibarStyle.starPlateSize)
        let spacing = OmnibarStyle.buttonSpacing(scale: window.backingScaleFactor)
        #expect(abs(bar.chip.frame.minX - (group.frame.maxX - bar.frame.minX + spacing)) < 0.5, "the page icon follows the group")

        // With the keyboard the buttons leave, and the address starts where the card's rows do.
        field.note(.didBeginEditing)
        chrome.layoutSubtreeIfNeeded()
        #expect((group.isHidden || group.alphaValue == 0) && abs(bar.chip.frame.minX - OmnibarStyle.chipLeading) < 0.5)
        field.note(.didEndEditing(.blur))
        chrome.layoutSubtreeIfNeeded()
        #expect(!group.isHidden && group.alphaValue == 1 && bar.chip.frame.minX > group.frame.maxX - bar.frame.minX)

        // Out of the row: the toolbar's own layout and sizes.
        _ = field.takeTabRowField(nil, from: Self.pane)
        chrome.layoutSubtreeIfNeeded()
        #expect(BrowserNavigationRowTests.rest(chrome) == BrowserNavigationRowTests.rest(rest), "back as a row that never left")
        #expect(chrome.backButton.frame == rest.backButton.frame && bar.chip.frame == rest.addressBar.chip.frame)
        #expect(try #require(chrome.toolbar.subviews.firstIndex(of: group)) < #require(chrome.toolbar.subviews.firstIndex(of: bar)))
    }

    @Test func thePageIconFollowsTheGroupWhenForwardHides() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: true)
        defer { window.close() }
        _ = try #require(chrome.hosted.rowField.takeTabRowField(Self.offer(), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        let (bar, group) = (chrome.addressBar, chrome.navigationGroup)
        let spacing = OmnibarStyle.buttonSpacing(scale: window.backingScaleFactor)
        let before = bar.chip.frame.minX
        chrome.forwardButton.isHidden = true // a narrow toolbar hides Forward (`BrowserToolbarLayout`)
        chrome.hosted.rowField.report() // the chrome's layout calls it
        chrome.layoutSubtreeIfNeeded()
        #expect(abs(before - bar.chip.frame.minX - (OmnibarStyle.starPlateSize + spacing)) < 0.5, "one button and one gap less")
        #expect(abs(bar.chip.frame.minX - (group.frame.maxX - bar.frame.minX + spacing)) < 0.5)
    }

    /// Beside the window's own Back and Forward a second pair read as a bug (2026-12-04): the field keeps Reload alone,
    /// and the window's two walk the page's history.
    @Test func aFieldBesideTheWindowsBackAndForwardKeepsReloadAlone() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: true)
        defer { window.close() }
        let field = chrome.hosted.rowField
        var changes = 0
        chrome.onWindowHistoryChange = { changes += 1 }
        #expect(chrome.windowPageHistory == nil, "a field with its own buttons keeps its page's history")
        _ = try #require(field.takeTabRowField(Self.offer(windowNavigates: true), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        let (bar, group) = (chrome.addressBar, chrome.navigationGroup)
        #expect(chrome.backButton.isHidden && chrome.forwardButton.isHidden && !chrome.reloadButton.isHidden && !group.isHidden)
        #expect(group.frame.minX == 5 + OmnibarStyle.badgesTrailingInset && group.frame.width == OmnibarStyle.starPlateSize, "Reload alone, where Back was")
        let spacing = OmnibarStyle.buttonSpacing(scale: window.backingScaleFactor)
        #expect(abs(bar.chip.frame.minX - (group.frame.maxX - bar.frame.minX + spacing)) < 0.5, "the page icon follows Reload")
        #expect(changes == 1, "the window's buttons read the page's history from now on")

        let tab = try #require(chrome.tab as? MockBrowserTab)
        let history = try #require(chrome.windowPageHistory)
        #expect(!history.canGoBack && !history.goBack() && !tab.commands.contains(.goBack), "nothing older: the window's Back walks its trail")
        tab.simulate(.historyChanged(canGoBack: true, canGoForward: false))
        field.noteHistory(back: tab.state.canGoBack, forward: tab.state.canGoForward) // the chrome's render says it
        field.noteHistory(back: tab.state.canGoBack, forward: tab.state.canGoForward)
        #expect(changes == 2, "one call for one change")
        #expect(history.canGoBack && history.goBack() && tab.commands.contains(.goBack))

        // The window's buttons leave (the sidebar hides): the field's own two are back.
        _ = try #require(field.takeTabRowField(Self.offer(), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        #expect(!chrome.backButton.isHidden && !chrome.forwardButton.isHidden && chrome.windowPageHistory == nil && changes == 3)
        #expect(group.frame.width == 3 * OmnibarStyle.starPlateSize + 2 * spacing)

        // The page's history moves while the field has its own two. With the window's back again, the state the field
        // told them last is news again.
        field.noteHistory(back: false, forward: true)
        _ = try #require(field.takeTabRowField(Self.offer(windowNavigates: true), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        #expect(changes == 4)
        field.noteHistory(back: true, forward: false)
        #expect(changes == 5, "the window's buttons hear a state they heard before the field took the history back")
    }

    @Test func aFieldThatTookTheKeyboardBeforeTheRowCameIsOpenInIt() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: true)
        defer { window.close() }
        chrome.addressBar.controller.send(.focusGained(.programmatic))
        try #require(chrome.addressBar.isEditing)
        _ = try #require(chrome.hosted.rowField.takeTabRowField(Self.offer(), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        #expect(chrome.addressBar.frame.width == Self.block + Metrics.tabMaxWidth, "grown by one tab")
        #expect(chrome.navigationGroup.isHidden && abs(chrome.addressBar.chip.frame.minX - OmnibarStyle.chipLeading) < 0.5)
    }

    @Test func aLongAddressFadesOverATabTitlesLengthInTheRow() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: true)
        defer { window.close() }
        let cell = try #require(chrome.addressBar.field.cell as? AddressFieldCell)
        #expect(cell.overflowFadeWidth == Metrics.space6, "the toolbar row's fade")
        _ = chrome.hosted.rowField.takeTabRowField(Self.offer(), from: Self.pane)
        #expect(cell.overflowFadeWidth == PaneTabRowFieldRow.titleFadeWidth && PaneTabRowFieldRow.titleFadeWidth == Metrics.space6 + Metrics.space2)
    }

    @Test func theFieldGrowsByOneTabWithTheKeyboard() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: false)
        defer { window.close() }
        let field = chrome.hosted.rowField
        _ = field.takeTabRowField(Self.offer(), from: Self.pane)
        var changes = 0
        field.onTabRowFieldChange = { changes += 1 }
        field.note(.didBeginEditing)
        chrome.layoutSubtreeIfNeeded()
        #expect(changes > 0, "the pane moves its tabs in the same turn")
        #expect(chrome.addressBar.frame.width == Self.block + Metrics.tabMaxWidth)
        #expect(field.takeTabRowField(Self.offer(), from: Self.pane)?.lead == Self.block + Metrics.tabMaxWidth + 6)
        field.note(.didEndEditing(.blur))
        chrome.layoutSubtreeIfNeeded()
        #expect(chrome.addressBar.frame.width == Self.block)
    }

    @Test func aRowTooNarrowForTheFieldAndTwoTabsKeepsTheFieldUnderIt() {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (rest, restWindow) = Self.chrome(navigation: false)
        defer { restWindow.close() }
        let (chrome, window) = Self.chrome(navigation: false)
        defer { window.close() }
        let field = chrome.hosted.rowField
        #expect(field.takeTabRowField(Self.offer(), from: Self.pane) != nil)
        chrome.layoutSubtreeIfNeeded()
        let least = 5 + Self.block + 2 * Metrics.tabMaxWidth
        #expect(field.takeTabRowField(Self.offer(width: least), from: Self.pane) != nil, "room for the field and two tabs")
        #expect(field.takeTabRowField(Self.offer(width: least - 1), from: Self.pane) == nil)
        #expect(!field.inRow && chrome.addressBar.pill.tabFillShare == nil)
        #expect(BrowserNavigationRowTests.rest(chrome) == BrowserNavigationRowTests.rest(rest), "back as a row that never left")
        #expect(chrome.toolbarRowHeight == rest.toolbarRowHeight)
    }

    @Test func newTabOnlyKeepsABrowserTabsFieldInItsOwnRow() {
        Self.placement(.newTab)
        defer { Self.placement(nil) }
        let (tab, tabWindow) = Self.chrome(navigation: true)
        defer { tabWindow.close() }
        let (page, pageWindow) = Self.chrome(navigation: false, newTabRow: true)
        defer { pageWindow.close() }
        #expect(tab.hosted.rowField.takeTabRowField(Self.offer(), from: Self.pane) == nil)
        #expect(page.hosted.rowField.takeTabRowField(Self.offer(), from: Self.pane) != nil)
        Self.placement(.toolbar)
        #expect(page.hosted.rowField.takeTabRowField(Self.offer(), from: Self.pane) == nil, "the shipped placement: no field in the tab row")
    }

    @Test func theFieldDimsWithTheTabsInAWindowThatIsNotMain() {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: false)
        defer { window.close() }
        _ = chrome.hosted.rowField.takeTabRowField(Self.offer(dims: true), from: Self.pane)
        #expect(chrome.addressBar.pill.tabFillShare == PaneTabRowFieldRow.backgroundWindowFillShare)
        _ = chrome.hosted.rowField.takeTabRowField(Self.offer(), from: Self.pane)
        #expect(chrome.addressBar.pill.tabFillShare == 1)
    }

    @Test func aPaneTheChromeLeftWithdrawsOnlyItsOwnOffer() {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: false)
        defer { window.close() }
        let (field, next) = (chrome.hosted.rowField, NSObject())
        _ = field.takeTabRowField(Self.offer(), from: Self.pane)
        _ = field.takeTabRowField(Self.offer(), from: next) // the chrome moved to another pane, which laid out first
        #expect(field.takeTabRowField(nil, from: Self.pane) == nil)
        #expect(field.inRow, "the field keeps the row of the pane that shows it")
        #expect(field.takeTabRowField(nil, from: next) == nil)
        #expect(!field.inRow)
    }

    @Test func aFieldAfterTheTrafficLightsKeepsTheGapToTheFirstTab() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (chrome, window) = Self.chrome(navigation: false)
        defer { window.close() }
        let take = try #require(chrome.hosted.rowField.takeTabRowField(Self.offer(leading: 80), from: Self.pane))
        chrome.layoutSubtreeIfNeeded()
        #expect(chrome.addressBar.frame.minX == 80)
        #expect(take.lead + 5 == 80 + Self.block + 6, "the strip's own gap before its first tab is part of the gap")
    }
}
