import AppKit
public import CmuxNextDesign
import QuartzCore

/// A browser chrome's address field in the pane's tab row (``OmnibarPlacement``; prototype). The chrome keeps its one
/// toolbar row and puts it over the tab row: the field, a tab tall and filled as the selected tab, starts where the
/// first tab did and is one and a half tabs wide, with Back, Forward and Reload inside its fill; the tabs start after
/// it; the toolbar buttons sit at the row's trailing end, before the pane's own. With the keyboard the field grows by
/// up to one tab and the tabs move with it. The pane lays the chrome under its tab row for this and gives the row's numbers at each
/// layout (``PaneTabRowFieldHosting``). A row with no room for the field and two whole tabs keeps the field under it.
@MainActor
public final class BrowserTabRowField: PaneTabRowFieldHosting {
    private weak var chrome: BrowserChromeView?
    /// The chrome is a New Tab page's row (``NewTabOmnibarRow``): ``OmnibarPlacement/newTab`` puts only its field in the tab row.
    var isNewTabRow = false
    /// The row is a pane's own field for tabs with none (a terminal, a chat): it shows no toolbar buttons.
    private var fieldOnly = false
    /// The pane's offer; nil: the pane has no row for the field.
    private var offer: PaneTabRowFieldOffer?
    /// The pane whose offer the field holds.
    private weak var owner: AnyObject?
    /// The field is in the tab row now.
    private(set) var inRow = false
    /// The field has the keyboard: wider.
    private var isOpen = false
    /// The field's trailing edge in the row; active only there.
    private var edge: NSLayoutConstraint?
    /// The extension slot right after the field; active only out of the row.
    private var slotAfterField: NSLayoutConstraint?
    /// What the field told its pane it takes of the row.
    private var take: PaneTabRowFieldTake?
    /// The navigation buttons have the tab row's size.
    private var sizedInRow = false
    /// Counts the row's moves: each takes its own animation key, so one in flight stacks.
    private var moves = 0
    public var onTabRowFieldChange: (() -> Void)?

    /// The field of `chrome`, a pane's content or a New Tab page's row, for the pane's tab row.
    public static func host(of chrome: BrowserChromeView?) -> (any PaneTabRowFieldHosting)? { chrome?.hosted.rowField }

    /// Whether `bar` is the field of a chrome that draws it in the tab row.
    static func isInTabRow(_ bar: NSView) -> Bool { chrome(over: bar)?.hosted.rowField.inRow ?? false }

    /// The chrome that holds `view`.
    private static func chrome(over view: NSView) -> BrowserChromeView? {
        var next = view.superview
        while let current = next {
            if let chrome = current as? BrowserChromeView { return chrome }
            next = current.superview
        }
        return nil
    }

    /// The chrome's link from its field to its extension slot, which the tab row breaks: the field ends at ``edge``
    /// there and the buttons stay at the row's end.
    func keep(_ constraint: NSLayoutConstraint, of chrome: BrowserChromeView) -> NSLayoutConstraint {
        (self.chrome, slotAfterField) = (chrome, constraint)
        return constraint
    }

    /// The row is a pane's own field for tabs with none: no toolbar buttons.
    func showFieldOnly() {
        fieldOnly = true
        for view in [chrome?.extensionSlot as NSView?, chrome?.toolbarButtons] { view?.isHidden = true }
    }

    // MARK: What the chrome's constraints read (nil: the toolbar row's own)

    var height: CGFloat? { inRow ? offer?.height : nil }
    var barTop: CGFloat? {
        guard inRow, let offer, let chrome else { return nil }
        let scale = OmnibarStyle.scale(of: chrome)
        return OmnibarStyle.onPixels(offer.tabTop + (offer.tabHeight - OmnibarStyle.barHeight(scale: scale)) / 2, scale: scale)
    }
    var leading: CGFloat? { inRow ? offer?.leading : nil }
    var trailing: CGFloat? { inRow ? offer.map { $0.trailingInset + buttonSpacing } : nil }
    private var buttonSpacing: CGFloat { OmnibarStyle.buttonSpacing(scale: chrome.map(OmnibarStyle.scale(of:)) ?? 2) }

    // MARK: The row's shares

    /// The field, closed: one and a half tabs.
    private var block: CGFloat { (Metrics.tabMaxWidth * 1.5).rounded(.down) }
    /// The toolbar buttons at the row's end with the gaps around them; 0 before the first layout and with none.
    private var buttonsShare: CGFloat {
        guard !fieldOnly, let chrome, let gap = offer?.gap, chrome.toolbarButtons.frame.width > 0 else { return 0 }
        return chrome.toolbarButtons.frame.maxX - min(chrome.extensionSlot.frame.minX, chrome.toolbarButtons.frame.minX) + buttonSpacing + gap
    }
    /// What the row has for the field and the tabs.
    private var room: CGFloat { offer.map { $0.width - $0.leading - buttonsShare } ?? 0 }
    /// The row has room for the field and two whole tabs, by the pane's numbers alone: every tab of a pane answers the
    /// same, whatever toolbar buttons its chrome shows.
    private var fits: Bool { offer.map { $0.width - $0.leading - block >= 2 * Metrics.tabMaxWidth } ?? false }
    /// With the keyboard: up to one tab more, while one whole tab stays beside the field.
    private var grow: CGFloat { isOpen ? min(Metrics.tabMaxWidth, max(0, room - block - Metrics.tabMaxWidth)) : 0 }
    private var edgeConstant: CGFloat { (offer?.leading ?? 0) + block + grow }

    private var wantsRow: Bool {
        guard offer != nil, let chrome, chrome.toolbarPosition == .top, !chrome.isToolbarHidden, fits else { return false }
        switch OmnibarPlacement.current {
        case .toolbar: return false
        case .newTab: return isNewTabRow
        case .everywhere: return true
        }
    }

    private var currentTake: PaneTabRowFieldTake? {
        guard wantsRow, let offer else { return nil }
        return PaneTabRowFieldTake(lead: edgeConstant + offer.gap - offer.tabInset, trail: buttonsShare)
    }

    // MARK: PaneTabRowFieldHosting

    public func takeTabRowField(_ offer: PaneTabRowFieldOffer?, from pane: AnyObject) -> PaneTabRowFieldTake? {
        // The chrome moved to another pane, which made its offer first: the pane it left has nothing to withdraw.
        if offer == nil, let owner, owner !== pane { return nil }
        owner = offer == nil ? nil : pane
        self.offer = offer
        apply()
        take = currentTake
        return take
    }

    /// What the chrome's constraints and its field's fill read of the row: a change applies them again.
    private struct Applied: Equatable {
        var inRow: Bool
        var height, tabTop, tabHeight, leading, trailingInset: CGFloat?
        var dims: Bool
        var defers = false
    }
    private var applied = Applied(inRow: false, dims: false)

    /// Puts the row in the tab row or back under it, as the placement and the pane's offer say now.
    private func apply() {
        guard let chrome else { return }
        inRow = wantsRow
        if !inRow, isOpen {
            changeNavigation(animated: false) { isOpen = false }
        } else if inRow, !applied.inRow, !isOpen, chrome.addressBar.isEditing {
            changeNavigation(animated: false) { isOpen = true } // the field took the keyboard before the row came
        }
        let edge = edge ?? chrome.addressBar.trailingAnchor.constraint(equalTo: chrome.toolbar.leadingAnchor)
        self.edge = edge
        if inRow {
            slotAfterField?.isActive = false
            if edge.constant != edgeConstant { edge.constant = edgeConstant }
            edge.isActive = true
        } else {
            edge.isActive = false
            slotAfterField?.isActive = true
        }
        let row = inRow ? offer : nil
        let now = Applied(inRow: inRow, height: row?.height, tabTop: row?.tabTop, tabHeight: row?.tabHeight, leading: row?.leading,
                          trailingInset: row?.trailingInset, dims: row?.dims ?? false, defers: defersHistory)
        guard now != applied else { return }
        let deferred = applied.defers
        applied = now
        placeNavigation()
        if deferred != now.defers { history = nil; onWindowHistoryChange?() } // the window's Back and Forward read this page's history, or the trail's alone again
        chrome.addressBar.pill.tabFillShare = inRow ? (now.dims ? PaneTabRowFieldRow.backgroundWindowFillShare : 1) : nil
        chrome.density.reapply()
        chrome.needsLayout = true
        // A New Tab page places its row at the row's height, which follows where the field sits.
        (chrome.superview as? NewTabOmnibarRow)?.superview?.needsLayout = true
    }

    /// After each layout of the chrome: the toolbar buttons' width decides where the tabs end; a change lays the pane
    /// out again. The layout can hide or show Forward, so the field's content takes its inset again.
    func report() {
        insetContent()
        guard offer != nil, currentTake != take else { return }
        onTabRowFieldChange?()
    }

    // MARK: Back, Forward and Reload

    /// In the tab row Back, Forward and Reload sit inside the field's fill, in plates of the star's size: beside a sidebar the
    /// window's own Back and Forward are 120 pt away, and a second bare pair there read as a bug (2026-12-04). They
    /// leave while the field has the keyboard, so the address starts where the card's rows do.
    private var navigationShows: Bool { (chrome?.showsNavigation ?? false) && !isOpen }
    /// The window's own Back and Forward show (``PaneTabRowFieldOffer/windowNavigates``): two more in the row beside
    /// them read as a bug (2026-12-04), so the field keeps Reload alone and the window's two walk this page's history
    /// first (``BrowserTabPageHistory``, history.md 4.2b).
    var defersHistory: Bool { inRow && (chrome?.showsNavigation ?? false) && (offer?.windowNavigates ?? false) }
    /// Called when ``defersHistory`` changes, and when the page's history changes while it holds.
    var onWindowHistoryChange: (() -> Void)?
    private var history: (back: Bool, forward: Bool)?

    /// The chrome rendered its tab's state: the window's buttons hear a change of the history they walk.
    func noteHistory(back: Bool, forward: Bool) {
        guard defersHistory, history.map({ $0 != (back, forward) }) ?? true else { return }
        history = (back, forward)
        onWindowHistoryChange?()
    }
    /// The group's gap to the field's start: the star's to the field's end.
    var navigationLeading: CGFloat? { inRow ? offer.map { $0.leading + OmnibarStyle.badgesTrailingInset } : nil }

    /// The side of `button` in the tab row: the star's plate, around the toolbar's own glyph. Nil for every other
    /// button: the toolbar's side.
    static func navigationSide(of button: NSView) -> CGFloat? {
        guard let chrome = chrome(over: button), button.superview === chrome.hosted.navigation, chrome.hosted.rowField.inRow else { return nil }
        return OmnibarStyle.starPlateSize
    }

    /// What `bar`'s own content (the page icon, then the address) starts after: the group inside its fill.
    static func contentInset(of bar: NSView?) -> CGFloat { bar.flatMap(chrome(over:))?.hosted.rowField.contentInset ?? 0 }
    private var contentInset: CGFloat {
        guard inRow, navigationShows, let chrome else { return 0 }
        let count = CGFloat(chrome.hosted.navigation.arrangedSubviews.filter { !$0.isHidden }.count)
        return max(0, OmnibarStyle.badgesTrailingInset + count * (OmnibarStyle.starPlateSize + buttonSpacing) - OmnibarStyle.chipLeading)
    }

    /// The group and the field take their places for the row they are in: in the tab row the field starts at the
    /// row's inset with the group over it, out of it the field starts after the group.
    private func placeNavigation() {
        guard let chrome, let after = chrome.hosted.fieldAfterNavigation, let inset = chrome.hosted.fieldAtInset else { return }
        let (group, bar, beside) = (chrome.hosted.navigation, chrome.addressBar, chrome.showsNavigation && !inRow)
        if after.isActive != beside {
            (beside ? inset : after).isActive = false
            (beside ? after : inset).isActive = true
        }
        let views = chrome.toolbar.subviews
        if let groupAt = views.firstIndex(of: group), let barAt = views.firstIndex(of: bar), (groupAt > barAt) != inRow {
            chrome.toolbar.addSubview(group, positioned: inRow ? .above : .below, relativeTo: bar) // a reorder: the constraints stay
        }
        let defers = defersHistory
        if chrome.backButton.isHidden != defers { chrome.backButton.isHidden = defers }
        let forward = defers || !chrome.toolbarLayout.showsForward
        if chrome.forwardButton.isHidden != forward { chrome.forwardButton.isHidden = forward }
        if sizedInRow != inRow { // the buttons read their side again (``navigationSide(of:)``)
            sizedInRow = inRow
            for case let button as ChromeIconButton in group.arrangedSubviews { button.density.reapply() }
        }
        insetContent()
    }

    /// The field's own content starts after the group now (``contentInset``).
    private func insetContent() {
        guard let bar = chrome?.addressBar else { return }
        let lead = bar.constraints.first { $0.firstItem === bar.chip && $0.firstAttribute == .leading && $0.secondItem === bar }
        let constant = OmnibarStyle.chipLeading + contentInset
        if let lead, lead.constant != constant { lead.constant = constant }
    }

    /// Shows or hides Back, Forward and Reload after `change` (the chrome's ``BrowserChromeView/setShowsNavigation(_:animated:)``,
    /// or the field in the tab row takes or gives up the keyboard). `animated`: the row takes its new layout now and
    /// the render server shows the change on the `move` spring (``MotionMove``, additive: no main-thread work per
    /// frame), so the motion runs from the commit of the tab switch that asked for it. A per-frame layout of the row
    /// froze for about 150 ms after a switch, while the window's commits waited on the page (recorded 2026-12-02),
    /// then jumped. At once with Reduce Motion, speed off, or no window. A change during a slide stacks on it, from
    /// what is on screen.
    func changeNavigation(animated: Bool, _ change: () -> Void) {
        guard let chrome else { return change() }
        let (group, bar, toolbar) = (chrome.hosted.navigation, chrome.addressBar, chrome.toolbar)
        let move = animated ? MotionMove.spring(.move, in: Motion.overlays, window: chrome.window) : nil
        if move != nil { toolbar.layoutSubtreeIfNeeded() } // the place the slide starts from
        let from = (shows: navigationShows, bar: bar.frame.minX, content: bar.chip.frame.minX, alpha: group.isHidden ? 0 : group.alphaValue)
        change()
        placeNavigation()
        let shows = navigationShows
        guard shows != from.shows else { return }
        chrome.hosted.change += 1
        let turn = chrome.hosted.change
        group.isHidden = false
        group.alphaValue = shows ? 1 : 0
        guard let move else {
            group.isHidden = !shows
            group.alphaValue = 1
            return
        }
        toolbar.layoutSubtreeIfNeeded()
        let (offset, inner) = (from.bar - bar.frame.minX, from.content - bar.chip.frame.minX)
        CATransaction.begin()
        CATransaction.setMainCompletion { [weak self, weak chrome] in
            // The group leaves once its fade ends, unless a newer change brought it back.
            guard let self, let chrome, chrome.hosted.change == turn, !self.navigationShows else { return }
            chrome.hosted.navigation.isHidden = true
            chrome.hosted.navigation.alphaValue = 1
        }
        let key = "navigation.slide.\(turn)"
        group.layer?.add(move.additive("opacity", from: from.alpha - (shows ? 1 : 0), to: 0), forKey: key)
        if offset != 0 { bar.slideLeadingEdge(by: offset, move: move, key: key) }
        // In the tab row the field stays and its content makes room for the group, or takes it back.
        if inner != 0 { for view in [bar.chip, bar.field as NSView] { view.layer?.add(move.additive("position.x", from: inner, to: 0), forKey: key + ".in") } }
        CATransaction.commit()
    }

    // MARK: Open and close

    /// The field takes or gives up the keyboard.
    func note(_ event: OmnibarEvent) {
        setOpen(event == .didBeginEditing, animated: true)
    }

    /// The field grows, or shrinks back, and the pane moves its tabs in the same turn. `animated`: on the `move`
    /// spring, in the render server (``MotionMove``); at once with Reduce Motion.
    func setOpen(_ open: Bool, animated: Bool) {
        guard inRow, open != isOpen, let edge, let chrome else { return }
        let move = animated ? MotionMove.spring(.move, in: Motion.overlays, window: chrome.window) : nil
        if move != nil { chrome.toolbar.layoutSubtreeIfNeeded() }
        let before = chrome.addressBar.frame
        changeNavigation(animated: animated) { isOpen = open }
        moves += 1
        edge.constant = edgeConstant
        report()
        guard let move else { return }
        chrome.toolbar.layoutSubtreeIfNeeded()
        slide(chrome.addressBar, from: before, move: move, key: "tabRow.open.\(moves)")
    }

    // MARK: From one row to the next

    /// Where the row draws now, in window coordinates, as it shows (a move in flight included).
    func snapshot() -> OmnibarRowSnapshot? {
        guard let chrome, chrome.window != nil, !chrome.isToolbarHidden, !chrome.isHiddenOrHasHiddenAncestor else { return nil }
        let (addressBar, toolbar) = (chrome.addressBar, chrome.toolbar)
        var bar = addressBar.frame
        if let layer = addressBar.layer, let shown = layer.presentation() {
            bar.origin.x += shown.position.x - layer.position.x
            bar.origin.y += shown.position.y - layer.position.y
        }
        if let layer = addressBar.pill.layer, let shown = layer.presentation() { bar.size.width += shown.bounds.width - layer.bounds.width }
        return OmnibarRowSnapshot(bar: toolbar.convert(bar, to: nil), buttons: fieldOnly ? nil : toolbar.convert(chrome.toolbarButtons.frame, to: nil))
    }

    /// The row starts where `snapshot` drew and moves to its own layout on the `move` spring.
    func move(from snapshot: OmnibarRowSnapshot) {
        guard let chrome, chrome.window != nil, !chrome.isHiddenOrHasHiddenAncestor,
              let move = MotionMove.spring(.move, in: Motion.overlays, window: chrome.window) else { return }
        let toolbar = chrome.toolbar
        toolbar.layoutSubtreeIfNeeded()
        moves += 1
        let key = "tabRow.move.\(moves)"
        slide(chrome.addressBar, from: toolbar.convert(snapshot.bar, from: nil), move: move, key: key)
        guard !fieldOnly, let shown = snapshot.buttons else { return } // a row with no buttons: these show at once
        let buttons = toolbar.convert(shown, from: nil)
        let (dx, dy) = (buttons.maxX - chrome.toolbarButtons.frame.maxX, buttons.minY - chrome.toolbarButtons.frame.minY)
        for view in [chrome.extensionSlot as NSView, chrome.toolbarButtons, chrome.hosted.navigation] {
            if dx != 0, view !== chrome.hosted.navigation { view.layer?.add(move.additive("position.x", from: dx, to: 0), forKey: key + ".x") }
            if dy != 0 { view.layer?.add(move.additive("position.y", from: dy, to: 0), forKey: key + ".y") }
        }
    }

    /// Shows `bar` at `old` (a frame in its superview) and moves it to its frame now on `move`: the whole bar moves by
    /// the origin's change, and its width changes at the trailing edge (the fill, the ring and the trailing badges).
    private func slide(_ bar: AddressBarView, from old: CGRect, move: MotionMove, key: String) {
        let now = bar.frame
        let (dx, dy, dw) = (old.minX - now.minX, old.minY - now.minY, old.width - now.width)
        if dx != 0 { bar.layer?.add(move.additive("position.x", from: dx, to: 0), forKey: key + ".x") }
        if dy != 0 { bar.layer?.add(move.additive("position.y", from: dy, to: 0), forKey: key + ".y") }
        guard dw != 0 else { return }
        bar.pill.slideWidth(by: dw, move: move, key: key + ".w")
        bar.badges.layer?.add(move.additive("position.x", from: dw, to: 0), forKey: key + ".w")
    }
}

/// Where an omnibar row drew at one moment, in window coordinates: the next row starts its move there.
@MainActor
struct OmnibarRowSnapshot {
    var bar: CGRect
    /// The toolbar buttons; nil: the row showed none (a pane's own field row).
    var buttons: CGRect?
}
