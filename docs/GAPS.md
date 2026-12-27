# Known gaps

Worth knowing before you build on this. A change that closes a gap removes it here. A change that leaves a new one adds it.

## Text

- Character widths cover East Asian and common emoji ranges, not the full Unicode tables.
- There is no grapheme clustering. A joined emoji, such as a family or a skin tone, is measured and drawn as separate characters.
- Wrapping breaks at spaces only. There is no hyphenation and no line-breaking rule for CJK.
- Text runs left to right. There is no bidirectional ordering.

## Runtime

- `Cmd` has only `none` and `quit`. There are no timers, messages or background tasks.
- A resize is noticed when input arrives or at the next tick, not when it happens.
- Ctrl+Z does not suspend the app.
- Pasted text arrives as separate key presses.
- Colors are sent as given, whatever the terminal supports. `NO_COLOR` is ignored.
- Mouse reports must be in SGR form. Movement without a button held is not reported.
- `Focus` is an index. It does not know your fields, so a new field means updating the count and the dispatch.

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
