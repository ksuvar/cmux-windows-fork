// While a search shows, the category page stays mounted and laid out in its place (SettingsApp,
// layout.css `content-visibility: hidden`): the key that ends the search shows it as it was, and
// builds none of its effects again. The page's own keys stop while it is hidden (pageShown.ts).
import { afterAll, afterEach, expect, test } from "bun:test";
import { installDom } from "./testDom";
import type { Rendered } from "./testing";

const restore = installDom();
afterAll(() => restore());
const { changeValue, fire, renderCard, renderPage, run, settle } = await import("./testing");
const { AppearanceBar } = await import("./components/AppearanceBar");

let page: Rendered | null = null;
afterEach(() => {
  page?.unmount();
  page = null;
});

const field = () => page!.container.querySelector<HTMLInputElement>("[data-settings-search]")!;

test("a search and the key that ends it take down and build again none of the page's listeners", async () => {
  // A hidden Activity ran every effect cleanup of the page on the first letter and every effect
  // again on the key that ended the search (real app: that key's p50 10 ms, 7 kept laid out).
  // Accounts' card reads its sign-ins again when the window comes back (a window focus listener).
  // The page's own listeners: those added while it loads. A search's results add and take their
  // own (a row's editor), which leave with the results.
  const pageListeners = new Set<unknown>();
  let loading = true;
  const taken: unknown[] = [];
  const add = window.addEventListener.bind(window);
  const remove = window.removeEventListener.bind(window);
  window.addEventListener = ((type: string, listener: unknown, ...rest: unknown[]) => {
    if (loading && type === "focus") pageListeners.add(listener);
    return (add as (...args: unknown[]) => void)(type, listener, ...rest);
  }) as typeof window.addEventListener;
  window.removeEventListener = ((type: string, listener: unknown, ...rest: unknown[]) => {
    if (pageListeners.has(listener)) taken.push(listener);
    return (remove as (...args: unknown[]) => void)(type, listener, ...rest);
  }) as typeof window.removeEventListener;
  try {
    page = await renderPage({ path: "/settings/accounts" });
    await settle();
    loading = false;
    // The page listens: the check below is not empty.
    expect(pageListeners.size).toBeGreaterThan(0);
    await changeValue(field(), "f");
    await settle();
    expect(page.container.querySelector("[data-search-results]")).not.toBeNull();
    await changeValue(field(), "");
    await settle();
    expect(page.container.querySelector("[data-category-page][data-shown]")).not.toBeNull();
  } finally {
    window.addEventListener = add;
    window.removeEventListener = remove;
  }
  expect(taken.length).toBe(0);
});
    await settle();
    // The page listens: the check below is not empty.
    expect(added.filter((type) => type === "focus").length).toBeGreaterThan(0);
    added.length = 0;
    removed.length = 0;
    await changeValue(field(), "f");
    await settle();
    expect(page.container.querySelector("[data-search-results]")).not.toBeNull();
    await changeValue(field(), "");
    await settle();
    expect(page.container.querySelector("[data-category-page][data-shown]")).not.toBeNull();
  } finally {
    window.addEventListener = add;
    window.removeEventListener = remove;
  }
  expect(removed.filter((type) => type === "focus")).toEqual([]);
  expect(added.filter((type) => type === "focus")).toEqual([]);
});

test("while a search hides the page, its Cmd-Z is not the page's undo; shown again, it is", async () => {
  page = await renderCard(
    <div data-category-page="">
      <AppearanceBar section="appearance" />
    </div>,
  );
  await run(() => page!.store.set("appearance.backgroundOpacity", 0.5));
  (document.activeElement as HTMLElement | null)?.blur();
  const press = () => fire(document.body, "keydown", { key: "z", metaKey: true });
  await press();
  expect(page.store.getSnapshot().rows.get("appearance.backgroundOpacity")?.value).toBe(0.5);
  page.container.querySelector("[data-category-page]")!.setAttribute("data-shown", "");
  await press();
  expect(page.store.getSnapshot().rows.get("appearance.backgroundOpacity")?.customized).toBe(false);
});
