# Data Model: Mouse Input & Immediate Resize

This feature adds no persisted or external data — it extends in-memory event
and widget-state shapes already defined in `src/event.zig` and `src/widget/`.

## MouseEvent

Carries a single decoded mouse occurrence.

| Field    | Type              | Notes |
|----------|-------------------|-------|
| `col`    | `u16`             | 0-based terminal column, clamped from the 1-based SGR-reported value. |
| `row`    | `u16`             | 0-based terminal row, clamped from the 1-based SGR-reported value. |
| `button` | `Button`          | `left`, `middle`, `right`, or `none` (used for `drag`/`scroll_*` where SGR encodes no button). |
| `action` | `Action`          | `press`, `release`, `drag`, `scroll_up`, `scroll_down`. |

**Validation rules**:
- `col`/`row` are clamped to `[0, u16_max]`; a malformed/out-of-range SGR sequence yields `event = null` from the parser (same convention `parseKey` already uses for unrecognized sequences).
- `scroll_up`/`scroll_down` always carry `button = .none` (SGR encodes wheel events in the button field's high bits, which the parser translates directly to the action instead).

**State transitions**: None — `MouseEvent` is a stateless, one-shot occurrence, mirroring `Key`.

## Event (extended)

Existing union in `src/event.zig`:

```
pub const Event = union(enum) {
    key: Key,
    mouse: MouseEvent,   // new
    resize: geometry.Size,
    tick,
};
```

No change to the existing three variants' semantics (FR-012).

## Per-widget mouse-interaction state (no new persisted fields)

These widgets gain a `handleMouse(event: MouseEvent, area: Rect) bool` method;
none require new stored fields beyond what they already track for keyboard
interaction:

| Widget       | Existing state reused                     | New behavior on mouse event |
|--------------|--------------------------------------------|------------------------------|
| `Button`     | `disabled`                                  | `release` inside `area` while not `disabled` → same effect as Enter/Space. |
| `Select`     | `open`, `selected`, popup scroll offset     | `press` inside closed field's `area` → `open = true`; `press` inside an open popup's option row → set `selected`, `open = false`. |
| `List`       | `selected` index, scroll offset             | `press` inside a visible row → `selected` = that row's index. |
| `Table`      | `selected` index, scroll offset             | Same as `List`, accounting for the header row. |
| `Tree`       | `selected` (flattened visible index)        | `press` inside a visible row → `selected` = that row's index. |
| `Slider`     | `value`                                     | `press`+`drag` on the track/handle → `value` tracks pointer column, clamped `min`/`max`/`step`; ends on `release`. |
| `Scrollbar`  | bound scroll offset (owned by caller)       | `press`+`drag` on the thumb → proportional offset update; ends on `release`. |
| `List`/`Table`/`Tree`/`TextArea` (scroll) | existing scroll offset | `scroll_up`/`scroll_down` inside `area` → offset -/+ fixed step, clamped to content bounds. |

No entity above needs a schema change; "drag in progress" is tracked by the
caller's own model (a `?Rect`/bool the app already needs for its own state,
consistent with how `Focus` is caller-owned today) rather than inside the
widget struct — this keeps widgets plain, allocation-free structs per
Principle II/III and avoids adding a "capture" concept to the library itself.

## Terminal resize signal state

| Field                     | Owner       | Type                      | Notes |
|---------------------------|-------------|---------------------------|-------|
| `resize_pending`          | `Terminal`  | `std.atomic.Value(bool)`  | Set by the `SIGWINCH` handler (async-signal-safe write only); cleared by `checkResize()` after re-querying size via `ioctl`. |

No change to `geometry.Size`, the existing resize event payload.
