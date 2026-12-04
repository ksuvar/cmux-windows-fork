import AppKit
@testable import CmuxNextDesign
import CmuxNextDesignTokens
import Testing

/// The pane's side of the address field in the tab row (``PaneTabRowFieldRow``, `OmnibarPlacement`): the pane offers
/// its tab row to the shown view's field, the strip takes what the field leaves, and a view with no field gets the
/// pane's own field row only where the field sits in every tab's row.
@MainActor @Suite(.serialized) struct PaneTabRowFieldRowTests {
    final class Field: NSView, PaneTabRowFieldHosting {
        var answer: PaneTabRowFieldTake?
        var offers: [PaneTabRowFieldOffer?] = []
        var onTabRowFieldChange: (() -> Void)?
        func takeTabRowField(_ offer: PaneTabRowFieldOffer?, from pane: AnyObject) -> PaneTabRowFieldTake? {
            offers.append(offer)
            return offer == nil ? nil : answer
        }
    }

    final class PaneView: NSView, PaneTabRowFieldPane { let rowField = PaneTabRowFieldRow() }

    @MainActor struct Pane {
        let view = PaneView(frame: NSRect(x: 0, y: 0, width: 1000, height: 600))
        let strip = NSView()
        let content = NSView()
        var row: PaneTabRowFieldRow { view.rowField }
        let frame = NSRect(x: 0, y: 0, width: 940, height: 41)

        init() { view.addSubview(strip) }

        func place(field: Field?, shows: Bool = true) {
            row.place(strip, in: frame, pane: view, content: shows ? content : nil, field: field, tabs: (5.5, 5), tools: 60)
        }
    }

    static func placement(_ value: OmnibarPlacement?) {
        TunableStore.shared.activate(file: nil)
        TunableStore.shared.register([OmnibarPlacement.tunable.descriptor])
        TunableStore.shared.set(OmnibarPlacement.tunable.key, value.map { TunableValue.choice($0.rawValue) })
    }

    @Test func theStripStartsAfterTheFieldAndEndsBeforeItsButtons() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (pane, field) = (Pane(), Field())
        field.answer = PaneTabRowFieldTake(lead: 306, trail: 100)
        pane.place(field: field)
        #expect(pane.strip.frame == NSRect(x: 306, y: 0, width: 940 - 100 - 306, height: 41))
        #expect(pane.row.liesUnderRow, "the view lies under the row: its field draws there")
        #expect(PaneTabRowFieldRow.followsField(pane.strip), "the strip's pane says that it starts after a field")
        let offer = try #require(field.offers.last ?? nil)
        #expect(offer.height == 41 && offer.tabTop == 5.5 && offer.tabInset == 5)
        #expect(offer.leading == 5, "no traffic lights over the row: the field starts where the first tab did")
        #expect(offer.width == 940 && offer.trailingInset == 60, "the row less the pane's own buttons")
        #expect(offer.gap == PaneTabRowFieldRow.gap(scale: 2) && abs(offer.gap - 4 * Metrics.tabBackgroundInset) <= 0.25, "twice the gap between two tabs, on pixels")
        #expect(pane.row.ownRow == nil, "a view with a field never gets the pane's own row")
        #expect(!offer.windowNavigates, "no window: no Back and Forward of its own beside the row")
    }

    @Test func aFieldThatDeclinesLeavesTheRowToTheTabs() {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (pane, field) = (Pane(), Field())
        var made = 0
        pane.row.makeOwnRow = { made += 1; return Field() }
        pane.place(field: field) // answer nil: too narrow for the field, or its toolbar is hidden
        #expect(pane.strip.frame == pane.frame)
        #expect(!pane.row.liesUnderRow && !PaneTabRowFieldRow.followsField(pane.strip))
        #expect(made == 0, "the view has a field: the pane adds none of its own")
    }

    @Test func theShippedPlacementOffersNoRow() {
        Self.placement(.toolbar)
        defer { Self.placement(nil) }
        let (pane, field) = (Pane(), Field())
        field.answer = PaneTabRowFieldTake(lead: 306, trail: 100)
        pane.place(field: field)
        #expect(field.offers.count == 1 && field.offers[0] == nil)
        #expect(pane.strip.frame == pane.frame)
        #expect(!pane.row.liesUnderRow)
    }

    @Test func aViewWithNoFieldGetsThePanesOwnRowOnlyEverywhere() throws {
        Self.placement(.newTab)
        defer { Self.placement(nil) }
        let (pane, own) = (Pane(), Field())
        own.answer = PaneTabRowFieldTake(lead: 306, trail: 0)
        var made = 0
        pane.row.makeOwnRow = { made += 1; return own }
        pane.place(field: nil)
        #expect(made == 0 && pane.strip.frame == pane.frame, "New Tab only: a terminal's row is the tabs'")

        Self.placement(.everywhere)
        pane.place(field: nil)
        pane.place(field: nil)
        #expect(made == 1, "made once, on its first use")
        #expect(own.superview === pane.view && !own.isHidden)
        #expect(own.frame == NSRect(x: 0, y: 0, width: 311, height: 41), "as wide as its field and the gap after it")
        #expect(pane.strip.frame.minX == 306)
        #expect(!pane.row.liesUnderRow, "the pane's row, not the view's: the view stays below the tab row")
        #expect(pane.row.shownOwnRow === own)

        pane.place(field: nil, shows: false)
        #expect(own.isHidden && pane.row.shownOwnRow == nil && pane.strip.frame == pane.frame)
    }

    @Test func theNextViewsFieldTakesTheRowAndTheLastGivesItUp() {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (pane, first, second) = (Pane(), Field(), Field())
        first.answer = PaneTabRowFieldTake(lead: 306, trail: 100)
        second.answer = PaneTabRowFieldTake(lead: 206, trail: 0)
        pane.place(field: first)
        pane.place(field: second)
        #expect(first.offers.last == .some(nil), "the field that left the pane hears that its row is gone")
        #expect(pane.strip.frame.minX == 206)
        pane.row.withdraw()
        #expect(second.offers.last == .some(nil))
        #expect(!pane.row.liesUnderRow && !PaneTabRowFieldRow.followsField(pane.strip), "a strip in a row with no field starts as the shipped one")
    }

    /// A window whose top row shows its own Back and Forward.
    final class HistoryWindow: NSWindow, TitlebarAccessoryHosting {
        var titlebarAccessoryFrame: CGRect? { nil }
        var titlebarShowsHistory = true
    }

    @Test func theOfferSaysWhenTheWindowShowsItsOwnBackAndForward() throws {
        Self.placement(.everywhere)
        defer { Self.placement(nil) }
        let (pane, field) = (Pane(), Field())
        let window = HistoryWindow(contentRect: pane.view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = pane.view
        field.answer = PaneTabRowFieldTake(lead: 306, trail: 100)
        pane.place(field: field)
        #expect(try #require(field.offers.last ?? nil).windowNavigates)
        window.titlebarShowsHistory = false
        pane.place(field: field)
        #expect(try !#require(field.offers.last ?? nil).windowNavigates, "the sidebar hid them: the field shows its own again")
    }

    /// Counts the layouts its strip asked of it.
    final class AskedPane: NSView {
        var asks = 0
        override var needsLayout: Bool {
            get { super.needsLayout }
            set { if newValue { asks += 1 }; super.needsLayout = newValue }
        }
    }

    @Test func aStripChangeLaysThePaneOutAgainOnlyWithAFieldPlacement() {
        let (pane, strip) = (AskedPane(), NSView())
        pane.addSubview(strip)
        Self.placement(.toolbar)
        defer { Self.placement(nil) }
        let before = pane.asks
        PaneTabRowFieldRow.relay(from: strip)
        #expect(pane.asks == before)
        Self.placement(.everywhere)
        PaneTabRowFieldRow.relay(from: strip)
        #expect(pane.asks == before + 1)
    }
}
