# Known gaps

Worth knowing before you build on this. A change that closes a gap removes it here. A change that leaves a new one adds it.

## Text

- A cell holds 28 bytes. A longer cluster loses its last parts.
- Terminals disagree on the width of joined emoji. The cells after one are always placed right, but the emoji itself may look cut or leave a blank.
- Hyphenation cuts long words anywhere, or at soft hyphens. There is no dictionary.
- Text runs left to right. There is no bidirectional ordering.

## Runtime

- Quitting waits for background tasks. One that blocks outside `std.Io` holds it up.
- Mouse reports must be in SGR form.
- `Cmd.pause` does nothing on Windows.
- `Cmd.copy` depends on the terminal. Some ignore it or ask first.

## Widgets

- `Table` shows at most 128 columns (`Table.max_columns`) and ignores the rest.
- Text made by a `ListSource` or `TableSource` is limited to 512 bytes per row or cell, unless it points at your own memory.
- `Tree` counts its selection in visible rows. Folding through its own methods keeps the selection on its node. Setting `expanded` yourself does not.
- Where two `Chart` series cross within a cell, the cell takes the color of the later one.
- `Block.join` connects borders of the same weight only.
- A frame can hold 128 different links.
- `TextArea` walks its text from the start to place the cursor. It suits notes, not files of many megabytes.
- Undo keeps the last 500 steps.
- `Accordion` shows at most 64 sections, and `StatusBar` 32 segments per side.
- `ScrollView` draws from a `Buffer` you own and fill. Content that is costly to draw is drawn in full.
- Double click does not select a word.
- A `Select` or `MultiSelect` search holds 64 bytes.
- `Button` reacts to the press of the mouse, not the release.
- Validation is setting `Field.error_message` yourself.

## Testing

- The terminal backend is only exercised by running the demo. Everything above it is tested without a terminal.
- Mouse reporting has not been tried on the Windows console.
- CI does not run on macOS.
