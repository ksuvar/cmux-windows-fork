import AppKit
import CmuxNextDesign
@testable import CmuxNextTabs
import CmuxNextTestSupport
import Testing

/// A scrolled tab strip that starts after a field in its row (``PaneTabRowFieldRow/followsField(_:)``, `OmnibarPlacement`): the tab
/// it brings into view at its leading edge starts at the edge, whole, as the strip's first tab does. The shipped strip
/// keeps a fade's length before it, which read as an empty slot beside the field (30 pt against the row's 6).
@MainActor @Suite(.serialized, .closesItsWindows) struct TabStripAfterFieldTests {
    /// A crowded strip, scrolled to its end, that then selects a tab hidden before its leading edge.
    private func strip(followsField: Bool, pinned: Int = 0, width: CGFloat = 854, reveal: String = "tab3") throws -> (TabStripView, NSWindow, TabLayoutSlot) {
        final class Pane: NSView, PaneTabRowFieldPane { let rowField = PaneTabRowFieldRow() }
        DesignSettings.shared.tabOverflow = .shrink
        let tabs = (0..<40).map { TabItem(id: TabID("tab\($0)"), title: "Tab \($0)", isPinned: $0 < pinned) }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 40), styleMask: [.borderless], backing: .buffered, defer: false)
        let strip = TabStripView(model: TabStripModel(tabs: tabs, selectedID: TabID("tab39")))
        strip.dragsWindowFromEmptySpace = false
        strip.frame = NSRect(x: 0, y: 0, width: width, height: TabStripView.preferredHeight)
        let pane = Pane(frame: strip.frame)
        pane.addSubview(strip)
        window.contentView = pane
        pane.rowField.note(strip, followsField: followsField) // the pane's layout says it
        strip.layoutSubtreeIfNeeded()
        strip.layoutSubtreeIfNeeded()
        try #require(strip.scrollOffset > 0, "the selected last tab did not scroll the strip")
        #expect(strip.edgeFade.edges.leading, "the edge cuts a tab: it fades, after a field too")
        strip.model.selectedID = TabID(reveal)
        strip.syncFromModel()
        strip.layoutSubtreeIfNeeded()
        return (strip, window, try #require(strip.result.slot(TabID(reveal))))
    }

    /// Pinned tabs too many to stay fixed scroll with the rest: one of them at the edge is whole too.
    @Test func aPinnedTabThatScrollsStartsAtTheEdgeWithNoFade() throws {
        let (strip, window, slot) = try strip(followsField: true, pinned: 30, width: 400, reveal: "tab1")
        defer { window.closeAfterTest() }
        try #require(strip.scrollMapping.band == 0 && slot.isPinned, "the pinned tabs did not scroll")
        #expect(slot.x - strip.scrollOffset == 0 && strip.scrollOffset > 0)
        #expect(!strip.edgeFade.edges.leading)
    }

    @Test func aTabBroughtIntoViewAfterAFieldStartsAtTheEdgeWithNoFade() throws {
        let (strip, window, slot) = try strip(followsField: true)
        defer { window.closeAfterTest() }
        #expect(slot.x - strip.scrollOffset == 0, "the tab starts where the strip's first tab does: one gap after the field")
        #expect(!strip.edgeFade.edges.leading, "a whole tab at the edge: no fade dims it")
        #expect(strip.edgeFade.edges.trailing)

        // A tab that shows, but under the fade's length from the edge, comes to the edge when it is selected.
        let next = try #require(strip.result.slot(TabID("tab5")))
        strip.scrollOffset = next.x - 10
        strip.model.selectedID = TabID("tab5")
        strip.syncFromModel()
        strip.layoutSubtreeIfNeeded()
        #expect(strip.scrollOffset == next.x && !strip.edgeFade.edges.leading, "no selected tab rests under the fade")
        strip.model.selectedID = TabID("tab3")
        strip.syncFromModel()
        strip.layoutSubtreeIfNeeded()

        // The strip scrolls on: the edge cuts a tab again, and fades.
        strip.scrollOffset += slot.width / 2
        strip.edgeFade.update()
        #expect(strip.edgeFade.edges.leading)

        // The field leaves the row: the shipped fade is back over the hidden tabs.
        strip.scrollOffset = slot.x
        (strip.superview as? any PaneTabRowFieldPane)?.rowField.note(strip, followsField: false)
        strip.edgeFade.update()
        #expect(strip.edgeFade.edges.leading)
    }

    @Test func theShippedStripKeepsItsFadeBeforeTheTab() throws {
        let (strip, window, slot) = try strip(followsField: false)
        defer { window.closeAfterTest() }
        #expect(slot.x - strip.scrollOffset == strip.metrics.scrollFadeWidth)
        #expect(strip.edgeFade.edges.leading)
    }
}
