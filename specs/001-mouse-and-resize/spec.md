# Feature Specification: Mouse Input & Immediate Resize

**Feature Branch**: `001-mouse-and-resize`

**Created**: 2026-09-20

**Status**: Draft

**Input**: User description: "Add mouse input support to zui's event parser (currently keys only) so mouse-aware widgets like Select, Slider, and Scrollbar can respond to clicks, drags, and scroll wheel; and replace the current polled resize detection with SIGWINCH-driven resize so terminal resizes are reflected immediately instead of on the next tick."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Click to select and activate (Priority: P1)

An app builder using zui wants their users to click a `Button`, click an item in a `List`/`Table`/`Tree`, or click a `Select` to open its popup and pick an option, instead of being limited to keyboard navigation.

**Why this priority**: Mouse clicking is the most commonly expected interaction in any terminal UI that claims mouse support, and it is the foundation the other mouse behaviors (drag, scroll) build on. Without it, "mouse support" delivers no visible value.

**Independent Test**: Can be fully tested headlessly by feeding the harness raw mouse-click escape sequences at known coordinates and asserting the corresponding widget's selection/activation state changed — delivers value on its own even before drag or scroll wheel support exists.

**Acceptance Scenarios**:

1. **Given** a running app with a focused `Select` in its closed state, **When** the user clicks inside the field's area, **Then** the popup opens.
2. **Given** an open `Select` popup, **When** the user clicks an option inside the popup, **Then** that option becomes selected and the popup closes.
3. **Given** a `Button` on screen, **When** the user clicks inside its area, **Then** it activates exactly as Enter/Space would.
4. **Given** a click at coordinates outside every interactive widget's area, **When** the click event is dispatched, **Then** no widget reacts and the app does not crash.

---

### User Story 2 - Drag to adjust a value or position (Priority: P2)

A user dragging a `Slider`'s handle, dragging a `Scrollbar`'s thumb, or dragging across a `TextArea`/`TextInput` to select text expects the value or view to track the pointer continuously while the mouse button stays down.

**Why this priority**: Drag is the natural extension of click for controls whose whole purpose is continuous adjustment; it's high-value but depends on click-level event plumbing already existing (P1).

**Independent Test**: Can be tested headlessly by feeding a mouse-down event at the handle's position, one or more mouse-move (drag) events at new coordinates, and a mouse-up event, then asserting the `Slider` value or `Scrollbar` position tracked each intermediate coordinate — independently verifiable without any click-based interaction implemented for other widgets.

**Acceptance Scenarios**:

1. **Given** a `Slider` with its handle at a given track position, **When** the user presses the mouse button on the handle and drags to a new column, **Then** the value updates continuously to match the drag position, clamped to `min`/`max`.
2. **Given** a `Scrollbar` with a visible thumb, **When** the user drags the thumb, **Then** the associated view's scroll offset updates proportionally.
3. **Given** a drag that moves outside the widget's own area while the button is still held, **When** further move events arrive, **Then** the widget continues to track the drag rather than losing capture.

---

### User Story 3 - Scroll wheel over scrollable content (Priority: P2)

A user hovers the mouse over a `List`, `Table`, `Tree`, `TextArea`, or any scrollable region and expects the scroll wheel to move the view or selection without needing to click first.

**Why this priority**: Scroll wheel is a high-frequency, low-effort interaction users expect immediately; it is independent of click/drag plumbing for widgets that don't otherwise handle mouse buttons, but ranks below click because click covers strictly more widgets (all of them, including non-scrollable ones like `Button`).

**Independent Test**: Can be tested headlessly by feeding scroll-up/scroll-down mouse events at coordinates inside a scrollable widget's area and asserting its scroll offset or selection index moved by the expected step — independently verifiable without click or drag support being present.

**Acceptance Scenarios**:

1. **Given** a `List` with more items than fit on screen, **When** the user scrolls down over it, **Then** the visible window advances by a fixed step and the selection (if any) stays within the new visible range.
2. **Given** a scrollable widget at the top of its content, **When** the user scrolls up, **Then** the view does not move past its start (no negative offset, no crash).
3. **Given** a scroll event at coordinates over a non-scrollable widget (e.g., a `Checkbox`), **When** dispatched, **Then** the event is ignored by that widget without error.

---

### User Story 4 - Resize reflected immediately (Priority: P1)

A user resizes their terminal window while a zui app is running and expects the layout to redraw at the new size right away, not only on the next timer tick.

**Why this priority**: This closes a documented, currently-visible correctness gap (README "Known gaps": resize is polled) that affects every app built on zui, independent of any mouse work — it is P1 because it is a standalone, high-confidence fix with its own test surface.

**Independent Test**: Can be tested headlessly by simulating a resize signal/event and asserting the harness reflects the new terminal dimensions on the very next render, with no intervening tick required — fully testable without any mouse feature present.

**Acceptance Scenarios**:

1. **Given** a running app at size 80x24, **When** the terminal is resized to 100x30 with no tick pending, **Then** the next frame renders at 100x30.
2. **Given** rapid, repeated resize signals arriving faster than frames render, **When** they are coalesced, **Then** the final rendered frame reflects only the latest size (no crash, no stale intermediate size stuck on screen).

### Edge Cases

- What happens when a mouse event's coordinates fall exactly on a widget's border/edge cell? (Must resolve consistently in favor of the widget whose declared `Rect` includes that cell, using the existing area-containment rule.)
- How does the system handle a mouse-up event with no matching prior mouse-down (e.g., button was pressed before the app started capturing events)? (Must be ignored safely, not treated as a drag release.)
- How does a click that lands on a `Select`'s open popup vs. the field underneath the popup get disambiguated? (Popup, being rendered last, takes priority per existing overlay/z-order convention.)
- What happens if a resize signal arrives mid-frame render? (The in-progress frame completes at the old size; the new size is picked up on the very next frame.)
- How is mouse input handled on a terminal that doesn't send mouse escape sequences at all (mode not supported)? (App continues to function via keyboard only; no crash, no spurious events.)

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The event parser MUST decode mouse press, release, move/drag, and scroll-wheel (up/down) escape sequences into a distinct mouse event type carrying button, action, and cell coordinates, alongside the existing key event type.
- **FR-002**: `Button` MUST activate on a left-button click released inside its rendered area (matching its existing Enter/Space activation behavior), and MUST NOT activate when `disabled`.
- **FR-003**: `Select` MUST open its popup on a click inside the closed field's area, and MUST select the clicked option and close on a click inside an open popup's option row.
- **FR-004**: `List`, `Table`, and `Tree` MUST move their selection to the row clicked, when the click lands inside a visible row.
- **FR-005**: `Slider` MUST update its value continuously while a left-button drag started on its area is held, tracking the pointer's column, clamped to `min`/`max`/`step`.
- **FR-006**: `Scrollbar` MUST update the bound view's scroll offset proportionally while its thumb is dragged.
- **FR-007**: Scrollable widgets (`List`, `Table`, `Tree`, `TextArea`) MUST adjust their scroll offset by a fixed step per scroll-wheel event received while the pointer is inside their area, and MUST clamp at the content start/end.
- **FR-008**: Widgets that do not use the mouse (e.g., `Checkbox`, `RadioGroup`, `Switch`, `NumberInput`) MAY ignore mouse events entirely in this feature; keyboard operation MUST remain the primary, fully-functional path for every widget regardless of mouse support level.
- **FR-009**: The terminal backend MUST enable/disable mouse reporting mode as part of entering/leaving raw mode (or an explicit opt-in call), so mouse escape sequences only arrive when the app has requested them.
- **FR-010**: The runtime MUST install a `SIGWINCH` handler (or platform-appropriate resize notification) and MUST cause the very next rendered frame to use the updated terminal size, without requiring an intervening `tick` event.
- **FR-011**: Multiple resize signals arriving before the next render MUST be coalesced into a single resize reflecting only the latest size.
- **FR-012**: Existing keyboard-only behavior for all widgets MUST remain unchanged — this feature is additive and MUST NOT alter any existing key-handling semantics or test expectations.
- **FR-013**: The event harness (`zui.testing.Harness`) MUST support injecting mouse events (in addition to raw key bytes) so mouse interactions are testable headlessly per this project's testing conventions.

### Key Entities

- **MouseEvent**: Represents a single mouse occurrence — button (left/right/middle/none), action (press/release/move/scroll-up/scroll-down), and the terminal cell coordinates (column, row) it occurred at.
- **Event**: The existing top-level union (`key`, `tick`, `resize`) gains a `mouse` variant carrying a `MouseEvent`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can complete a full form (select a dropdown option, drag a slider, scroll a list, click a submit button) using only the mouse, with zero keyboard input.
- **SC-002**: Every mouse-driven interaction added by this feature (click, drag, scroll) is covered by at least one headless test, matching this project's existing 100%-headless testing practice.
- **SC-003**: A terminal resize is visible in the very next rendered frame in 100% of manual verification runs (measured via the demo), with no observed one-tick lag.
- **SC-004**: No existing test in the current suite (221+ tests as of this spec) regresses as a result of this feature.

## Assumptions

- Target terminals support the standard SGR mouse-reporting escape sequence extension (`\x1b[<...`); older X10-only mouse protocols are out of scope.
- Mouse support is additive: it does not replace or deprecate any keyboard interaction, per this project's POSIX-terminal, keyboard-first heritage.
- "Immediate" resize means "on the next frame render after the signal," not literally synchronous with the OS signal delivery, since rendering still happens on the normal event-loop cadence.
- Windows is out of scope for both mouse input and `SIGWINCH` (POSIX-only, consistent with the project's current platform support).
- Right-click and middle-click are decoded but no shipped widget assigns them behavior in this feature; that is left for a future wave.
