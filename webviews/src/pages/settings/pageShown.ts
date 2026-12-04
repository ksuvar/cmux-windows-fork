// The category page stays mounted and laid out while a search shows (SettingsApp, layout.css
// `content-visibility: hidden`), and its effects keep running: a page key that listens on the
// document (Appearance's Cmd-Z, a popover's Escape) asks this first, so it does nothing while the
// search results show in the page's place.

/** Whether `node` sits on the category page while a search hides it. */
export function onHiddenPage(node: Element | null | undefined): boolean {
  return node?.closest("[data-category-page]:not([data-shown])") != null;
}
