// A search result's editor before the person reaches for it: the switch, menu button or slider as it
// looks, with none of its machinery (Base UI's switch, menu and field, their hooks and listeners). A
// one-letter search draws a screen of rows at once, and those editors were a third of the key's work
// (VM ablation, 2026-12-03); the sliders were most of what was left (2026-12-04). The row draws its real editor once the pointer enters it or it takes the
// focus (SettingRow `lazyEditor`), so every press, drag and key reaches the real control; a face
// that is activated anyway (VoiceOver, a script) does what the control does.
import {
  useCallback,
  useLayoutEffect,
  useRef,
  useState,
  type FocusEvent,
  type PointerEvent,
  type RefObject,
} from "react";
import { useSettingsSelector, useStore } from "../context";
import { displayNumber, rangeFill, unitLabel } from "../format";
import { effectiveNumber } from "../inheritance";
import type { SchemaRow } from "../schema";
import { text } from "../strings";
import { menuChoices, pickMenuChoice } from "./MenuEditor";
import { sizerText } from "./NumberField";
import { rangeDrag } from "../../../ui/rangeRelease";

/** The page's switch (ToggleEditor, ui/Switch over Base UI) as it draws: one button and its thumb. */
export function SwitchFace({
  row,
  checked,
  disabled,
  labelId,
}: {
  row: SchemaRow;
  checked: boolean;
  disabled: boolean;
  labelId: string;
}) {
  const store = useStore();
  const state = checked ? { "data-checked": "" } : { "data-unchecked": "" };
  return (
    <button
      type="button"
      role="switch"
      className="ui-switch"
      data-size="sm"
      data-face=""
      aria-checked={checked}
      aria-labelledby={labelId}
      disabled={disabled}
      data-disabled={disabled ? "" : undefined}
      {...state}
      onClick={() => void store.set(row.key, !checked)}
    >
      <span className="ui-switch-thumb" {...state} />
    </button>
  );
}

/**
 * A menu row's control (MenuEditor, editors/Select.tsx) as it draws: the native mirror and the menu
 * button with the shown value. Activated, it asks the row for its real menu (`onOpen`).
 */
export function MenuFace({
  row,
  value,
  disabled,
  labelId,
  onOpen,
}: {
  row: SchemaRow;
  value: unknown;
  disabled: boolean;
  labelId: string;
  onOpen(): void;
}) {
  const store = useStore();
  const { selected, options } = menuChoices(row, value);
  const valueId = `${labelId}-value`;
  return (
    <span className="select" data-face="">
      <select
        className="field ui-select-native"
        value={selected}
        disabled={disabled}
        aria-labelledby={labelId}
        aria-hidden="true"
        // ui-allow: an automation mirror, not a control (editors/Select.tsx).
        tabIndex={-1}
        onChange={(event) => pickMenuChoice(store, row, event.currentTarget.value)}
      >
        {options.map((option) => (
          <option key={option.value} value={option.value}>
            {option.label}
          </option>
        ))}
      </select>
      <span className="ui-select ui-select-shared">
        <button
          type="button"
          className="ui-button ui-select-button field"
          aria-labelledby={`${labelId} ${valueId}`}
          aria-haspopup="menu"
          aria-expanded={false}
          data-field-trigger=""
          disabled={disabled}
          data-disabled={disabled ? "" : undefined}
          onClick={onOpen}
        >
          <span id={valueId} className="ui-select-value">
            {options.find((option) => option.value === selected)?.label ?? ""}
          </span>
          <span className="ui-select-chevron" aria-hidden="true" />
        </button>
      </span>
    </span>
  );
}

/**
 * A slider row's control (NumberEditor and its NumberField) as it draws at rest: the slider and the
 * number field with its unit, as plain inputs. A change that reaches a face anyway (a script; the
 * keyboard's focus draws the real slider first) writes the value, as a released slider does.
 */
export function NumberFace({
  row,
  value,
  disabled,
  labelId,
}: {
  row: SchemaRow;
  value: unknown;
  disabled: boolean;
  labelId: string;
}) {
  const store = useStore();
  const effective = useSettingsSelector((state) => effectiveNumber(state, row)?.value ?? null);
  const known = useSettingsSelector((state) => effectiveNumber(state, row)?.known ?? false);
  const range = row.range!;
  const stored = typeof value === "number" ? value : null;
  // A drag on the face itself (the pointer was already over the row as the results drew).
  const [drag, setDrag] = useState<number | null>(null);
  const current = drag ?? stored ?? effective ?? range.placeholder;
  const inherited = drag === null && stored === null && known;
  // NumberField at rest: the value, else the inherited one dimmed, else the placeholder.
  const resting = drag ?? stored ?? (inherited ? effective : null);
  const shown = resting === null ? "" : displayNumber(resting, range);
  const placeholder = known ? "" : text(row.default_label);
  const unit = unitLabel(range);
  // A value the face's slider moved to and has not written yet.
  const pending = useRef<number | null>(null);
  const release = () => {
    const next = pending.current;
    if (next === null) return;
    pending.current = null;
    if (next === stored) {
      setDrag(null);
      store.previewEnd(row.key);
      return;
    }
    void store.set(row.key, next).then(() => {
      store.previewEnd(row.key);
      if (pending.current === null) setDrag(null);
    });
  };
  return (
    <span className="number-editor" data-face="" data-inherited={inherited ? "" : undefined}>
      <input
        type="range"
        className="slider"
        min={range.min}
        max={range.max}
        step={range.step}
        value={current}
        style={rangeFill(current, range.min, range.max)}
        disabled={disabled || range.min >= range.max}
        aria-labelledby={labelId}
        // As the real slider: each step previews, the release writes once (review, 2026-12-04: a face
        // that wrote each step sent a write per step of a drag).
        onChange={(event) => {
          const next = Math.min(Math.max(Number(event.currentTarget.value), range.min), range.max);
          pending.current = next;
          setDrag(next);
          store.preview(row.key, next);
        }}
        // The slider's own release handling (rangeRelease.ts): a release the page never hears, and
        // WebKit's thumb drag that ends with a mouseup and no pointerup, end it too.
        {...rangeDrag({ end: release })}
        onKeyUp={release}
      />
      <span className="number-field">
        <span className="number-sizer" data-value={sizerText(shown, placeholder)}>
          <input
            className="ui-field ui-input field number"
            data-variant="filled"
            data-size="md"
            data-inherited={inherited && effective !== null ? "" : undefined}
            type="text"
            inputMode="decimal"
            size={1}
            value={shown}
            placeholder={placeholder}
            disabled={disabled}
            data-disabled={disabled ? "" : undefined}
            aria-labelledby={labelId}
            readOnly
          />
        </span>
        {unit && <span className="unit">{unit}</span>}
      </span>
    </span>
  );
}

/** The window events that end a press on a row. */
const RELEASES = ["pointerup", "pointercancel", "mouseup"] as const;

/** The row's events that draw its real editor in place of the face. */
export interface WakeHandlers {
  onPointerEnter: () => void;
  onPointerDown: (event: PointerEvent<HTMLElement>) => void;
  onPointerUp: () => void;
  onFocus: (event: FocusEvent<HTMLElement>) => void;
}

/**
 * A lazy editor's wake (SettingRow): `live` is whether the real editor draws. The pointer entering
 * the row wakes it, as does the focus coming in from the keyboard, and then the real control takes
 * the focus the face had. A press does not wake the row: the face would leave between the press and
 * the release, so the click would miss it; the face does what the control does. `open()` wakes the
 * row and opens the real menu (a menu face activated).
 */
export function useFaceWake(lazy: boolean, frame: RefObject<HTMLElement | null>) {
  const [live, setLive] = useState(!lazy);
  // What the real editor focuses once it draws: the control the face had (a selector), or "open":
  // its menu button, which it then opens.
  const [handOff, setHandOff] = useState<string | null>(null);
  const pressed = useRef(false);
  useLayoutEffect(() => {
    if (!handOff || !live) return;
    setHandOff(null);
    const control = frame.current?.querySelector<HTMLElement>(handOff === "open" ? ".ui-select-button" : handOff);
    control?.focus();
    if (handOff === "open") control?.click();
  }, [handOff, live, frame]);
  const wake = useCallback(() => setLive(true), []);
  const on: WakeHandlers = {
    // Not while a press holds: a slider face being dragged stays until the drag ends.
    onPointerEnter: () => {
      if (!pressed.current) wake();
    },
    onPointerDown: (event) => {
      // A secondary press opens the row's menu, which takes its release: it is no press on a face.
      if (event.button > 0) return;
      pressed.current = true;
      // The press ends wherever the pointer is let go (or the press is taken away), in the row or
      // not; WebKit ends a slider thumb's drag with a mouseup and no pointerup (rangeRelease.ts).
      const release = () => {
        pressed.current = false;
        for (const type of RELEASES) window.removeEventListener(type, release, true);
      };
      for (const type of RELEASES) window.addEventListener(type, release, true);
    },
    onPointerUp: () => void (pressed.current = false),
    onFocus: (event) => {
      // A press on a face does what the control does on its click; a field's press only wants the
      // focus, so the real field takes it at once (the face's field is read-only).
      const field = event.target instanceof Element && event.target.matches('[data-face] input[type="text"]');
      if (pressed.current && !field) return;
      if (event.target instanceof Element && event.target.closest("[data-face]")) setHandOff(sameControl(event.target));
      setLive(true);
    },
  };
  const open = () => {
    setHandOff("open");
    setLive(true);
  };
  return { live, on, open };
}

/** The real editor's control that takes the focus a face's control had. */
function sameControl(target: Element): string {
  if (target.matches('input[type="range"]')) return 'input[type="range"]';
  if (target.matches("input")) return 'input[type="text"]';
  return '.ui-select-button, [role="switch"]';
}
