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

- `Table` shows at most 16 columns (`Table.max_columns`) and ignores the rest.
- `List`, `Tree`, `Select`, `Slider`, `Button` and the other inputs do not react to the mouse. `Table`, `Tabs`, `Scrollbar` and `Dialog` do.
- `List`, `Table`, `Tree` and `Tabs` have no `handleKey`. Call `selectNext` and the others yourself.
- `Tree` counts its selection in visible rows, so it points at another node when something above it folds.
- `Chart` draws one series, without axes, ticks or a legend.
- `NumberInput` takes whole numbers only.
- `TextInput` and `TextArea` have no selection, clipboard or undo.
- Validation is setting `Field.error_message` yourself.

## Testing

- The terminal backend is only exercised by running the demo. Everything above it is tested without a terminal.
- Mouse reporting has not been tried on the Windows console.
