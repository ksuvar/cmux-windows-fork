// While a search shows, the category page stays mounted and laid out in its place (SettingsApp,
// layout.css `content-visibility: hidden`): the key that ends the search shows it as it was, and
// builds none of its effects again. The page's own keys stop while it is hidden (pageShown.ts).
import { act } from "react";
import { afterAll, afterEach, expect, test } from "bun:test";
import { installDom } from "./testDom";
import type { Rendered } from "./testing";

const restore = installDom();
afterAll(() => restore());
const { changeValue, renderPage, settle } = await import("./testing");

let page: Rendered | null = null;
afterEach(() => {
  page?.unmount();
  page = null;
});

const field = () => page!.container.querySelector<HTMLInputElement>("[data-settings-search]")!;

test("a search and the key that ends it take down and build again none of the page's listeners", async () => {
  // A hidden Activity ran every effect cleanup of the page on the first letter and every effect
  // again on the key that ended the search (real app: that key's p50 10 ms, 7 kept laid out).
  page = await renderPage({ path: "/settings/appearance" });
  await settle();
  expect(page.container.querySelector("[data-appearance-bar]")).not.toBeNull();
  const doc = page.container.ownerDocument;
  const added: string[] = [];
  const removed: string[] = [];
  const add = doc.addEventListener.bind(doc);
  const remove = doc.removeEventListener.bind(doc);
  doc.addEventListener = ((type: string, ...rest: unknown[]) => {
    added.push(type);
    return (add as (...args: unknown[]) => void)(type, ...rest);
  }) as typeof doc.addEventListener;
  doc.removeEventListener = ((type: string, ...rest: unknown[]) => {
    removed.push(type);
    return (remove as (...args: unknown[]) => void)(type, ...rest);
  }) as typeof doc.removeEventListener;
  try {
    await changeValue(field(), "f");
    await settle();
    expect(page.container.querySelector("[data-search-results]")).not.toBeNull();
    await changeValue(field(), "");
    await settle();
  } finally {
    doc.addEventListener = add;
    doc.removeEventListener = remove;
  }
  // Appearance's Cmd-Z listens on the document (AppearanceBar).
  expect(removed.filter((type) => type === "keydown")).toEqual([]);
  expect(added.filter((type) => type === "keydown")).toEqual([]);
});

test("while a search shows, Cmd-Z is not the hidden page's undo; once it ends, it is again", async () => {
  page = await renderPage({ path: "/settings/appearance" });
  await settle();
  let undos = 0;
  page.store.undoAppearance = (async () => {
    undos += 1;
  }) as typeof page.store.undoAppearance;
  const View = page.container.ownerDocument.defaultView!;
  const cmdZ = async () =>
    act(async () => {
      page!.container.ownerDocument.body.dispatchEvent(
        new View.KeyboardEvent("keydown", { key: "z", metaKey: true, bubbles: true, cancelable: true }),
      );
    });
  await changeValue(field(), "f");
  await settle();
  await cmdZ();
  expect(undos).toBe(0);
  await changeValue(field(), "");
  await settle();
  await cmdZ();
  expect(undos).toBe(1);
});
