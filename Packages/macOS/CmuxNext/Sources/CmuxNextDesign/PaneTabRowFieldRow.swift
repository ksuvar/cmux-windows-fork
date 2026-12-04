public import AppKit

/// A pane whose tab row a field can sit in: its tab strip asks it whether it starts after one.
@MainActor public protocol PaneTabRowFieldPane: NSView { var rowField: PaneTabRowFieldRow { get } }

/// The pane's side of ``PaneTabRowFieldHosting``: offers the tab row to the field of the view the pane shows, keeps
/// what the field takes, and puts the tab strip beside it. A view with no field (a terminal, a chat) gets the pane's
/// own field row there (``OmnibarPlacement/everywhere``). When the field's width changes (it opens, it closes, another
/// tab's field takes another width), the strip slides to its new place on the `move` spring, with the field.
@MainActor
public final class PaneTabRowFieldRow {
    public typealias OwnRow = NSView & PaneTabRowFieldHosting
    /// The share of the selection fill a selected tab keeps in a window that is not main; the field's fill follows.
    public nonisolated static let backgroundWindowFillShare: CGFloat = 0.55
    /// How long the fade that clips a long tab title is; the field's address fades over the same length in the row.
    public static var titleFadeWidth: CGFloat { Metrics.space6 + Metrics.space2 }

    /// From the field to the first tab: twice the gap between two tabs, on the pixels of a `scale` display.
    public static func gap(scale: CGFloat) -> CGFloat { (4 * Metrics.tabBackgroundInset * scale).rounded() / max(scale, 1) }

    /// Whether `strip` starts after a field in its pane's row. A scrolled strip keeps a fade's length before the tab it
    /// brings into view, and beside a field that length read as an empty slot (30 pt against the row's 6, 2026-12-04):
    /// after a field the tab starts at the strip's edge, as its first tab does, and the edge fades only where it cuts a tab.
    public static func followsField(_ strip: NSView) -> Bool { (strip.superview as? any PaneTabRowFieldPane)?.rowField.following === strip }
    /// `strip` starts after a field in the row, or no longer (the pane's layout says, before it places the strip).
    public func note(_ strip: NSView, followsField: Bool) {
        if followsField { following = strip } else if following === strip { following = nil }
    }

    /// Makes the pane's own field row, on its first use.
    public var makeOwnRow: (() -> OwnRow?)?
    /// The pane's own field row, once made.
    public private(set) var ownRow: OwnRow?
    /// The shown view lies under the tab row: its field sits in it.
    public private(set) var liesUnderRow = false
    private weak var host: (any PaneTabRowFieldHosting)?
    /// What the field takes of the row; nil: no field sits in it.
    private var take: PaneTabRowFieldTake?
    /// The strip's lead and the pane's width at the last placement: a slide starts from there.
    private var placed: (lead: CGFloat, width: CGFloat)?
    /// The strip that starts after a field in the row now.
    private weak var following: NSView?
    private var slides = 0

    public init() {}

    /// The pane's own field row while it shows.
    public var shownOwnRow: OwnRow? { ownRow.flatMap { $0.isHidden ? nil : $0 } }

    /// Lays the tab row of `pane` out in `frame`: offers it to `field`, the field of the shown `content` (nil content:
    /// the pane has no row for a field now; nil field: the content has none, and the pane's own row may take it), then
    /// puts `strip` in what the field leaves. `tabs`: the tabs' top in the strip and the strip's gap before its first
    /// tab; `tools`: the width of the pane's own buttons at the row's end.
    public func place(_ strip: NSView, in frame: NSRect, pane: NSView, content: NSView?, field: (any PaneTabRowFieldHosting)?,
                      tabs: (top: CGFloat, inset: CGFloat), tools: CGFloat) {
        let placement = OmnibarPlacement.current
        var offer: PaneTabRowFieldOffer?
        if content != nil, placement != .toolbar, frame.height > 0 {
            offer = PaneTabRowFieldOffer(
                height: frame.height, tabTop: tabs.top, tabHeight: PaneChromeMetrics.current.tabHeight,
                leading: Self.leading(of: frame, in: pane, inset: tabs.inset), tabInset: tabs.inset, width: pane.bounds.width - tools,
                trailingInset: tools, gap: Self.gap(scale: pane.window?.backingScaleFactor ?? 2), dims: pane.window.map { !$0.isMainWindow } ?? false,
                windowNavigates: (pane.window as? any TitlebarAccessoryHosting)?.titlebarShowsHistory ?? false)
        }
        let next = content == nil ? nil : field
        if let host, host !== next { _ = host.takeTabRowField(nil, from: self) }
        host = next
        take = next?.takeTabRowField(offer, from: self)
        next?.onTabRowFieldChange = { [weak pane] in pane?.needsLayout = true }
        liesUnderRow = take != nil
        placeOwnRow(next == nil && placement == .everywhere ? offer : nil, in: frame, pane: pane, below: strip)

        let lead = take?.lead ?? 0, trail = take?.trail ?? 0
        let room = max(0, frame.width - trail)
        let inset = min(lead, max(0, room - 1))
        note(strip, followsField: take != nil)
        strip.frame = NSRect(x: frame.minX + inset, y: frame.minY, width: max(0, room - inset), height: frame.height)
        if let placed, placed.lead != inset, placed.width == pane.bounds.width, frame.height > 0,
           let move = MotionMove.spring(.move, in: Motion.overlays, window: strip.window) {
            slides += 1
            strip.layer?.add(move.additive("position.x", from: placed.lead - inset, to: 0), forKey: "tabRowField.slide.\(slides)")
        }
        placed = (inset, pane.bounds.width)
    }

    /// `strip` changed what a field beside it copies (the tabs' top, the selection fill of a window that is no longer
    /// main): its pane offers the row again.
    public static func relay(from strip: NSView?) {
        if OmnibarPlacement.current != .toolbar { strip?.superview?.needsLayout = true }
    }

    /// The pane's tab row is not its own now (a browser's band holds the strip): no field sits in it.
    public func withdraw() {
        if let host { _ = host.takeTabRowField(nil, from: self) }
        host = nil
        (take, liesUnderRow, placed) = (nil, false, nil)
        following = nil
        if let row = ownRow, !row.isHidden { _ = row.takeTabRowField(nil, from: self); row.isHidden = true }
    }

    /// The pane's own field row takes `offer` (nil: it hides). The row is as wide as its field and the gap after it,
    /// so it covers nothing else of the tab row.
    private func placeOwnRow(_ offer: PaneTabRowFieldOffer?, in frame: NSRect, pane: NSView, below strip: NSView) {
        if offer != nil, ownRow == nil, let made = makeOwnRow?() {
            ownRow = made
            pane.addSubview(made, positioned: .below, relativeTo: strip)
        }
        guard let row = ownRow else { return }
        guard let offer else {
            if !row.isHidden { _ = row.takeTabRowField(nil, from: self); row.isHidden = true }
            return
        }
        row.onTabRowFieldChange = { [weak pane] in pane?.needsLayout = true }
        take = row.takeTabRowField(offer, from: self)
        row.isHidden = take == nil
        guard let take else { return }
        let rowFrame = NSRect(x: frame.minX, y: frame.minY, width: take.lead + offer.tabInset, height: frame.height)
        if row.frame != rowFrame { row.frame = rowFrame }
    }

    /// Where a field in the row `frame` of `pane` starts: the strip's gap before its first tab, or after the window's
    /// traffic lights and titlebar accessory where they lie over the row (a pane at the window's top left with the
    /// sidebar hidden), as the strip's first tab does (`TabStripView.windowControlsInset`).
    private static func leading(of frame: NSRect, in pane: NSView, inset: CGFloat) -> CGFloat {
        guard let window = pane.window else { return inset }
        let row = pane.convert(frame, to: nil)
        var shown = CGRect.infinite
        var ancestor = pane.superview
        while let view = ancestor {
            shown = shown.intersection(view.convert(view.bounds, to: nil))
            ancestor = view.superview
        }
        guard let right = WindowTitlebar.windowControlsMaxX(over: row, shown: shown, lights: WindowTitlebar.trafficLightsFrame(in: window),
                                                            accessory: (window as? TitlebarAccessoryHosting)?.titlebarAccessoryFrame) else { return inset }
        return max(inset, ((right + Metrics.space3 - row.minX) * 2).rounded(.up) / 2)
    }
}
