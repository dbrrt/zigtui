# Known gaps

Worth knowing before you build on this. A change that closes a gap removes it here. A change that leaves a new one adds it.

## Text

- A cell holds 28 bytes. A longer cluster loses its last parts.
- Terminals disagree on the width of joined emoji. The cells after one are always placed right, but the emoji itself may look cut or leave a blank.
- Hyphenation cuts long words anywhere, or at soft hyphens. There is no dictionary.
- Right-to-left text is put in order, but Arabic letters are not joined, and the invisible marks that set a direction are ignored. A line longer than 1024 cells stays as it is stored.
- Right-to-left text starts at the left edge unless you align it, except in `TextInput` and `TextArea`. Highlights that a widget puts on part of a text may be off in it.

## Runtime

- Quitting waits for background tasks. One that blocks outside `std.Io` holds it up.
- Mouse reports must be in SGR form.
- `Cmd.pause` does nothing on Windows.
- Inline mode has no mouse events. Making the window narrower can leave a wrapped row of the last frame behind.
- With `Symbols.ascii`, `QrCode` and `Image` cannot be recognized, and the braille spinner does not seem to turn. Use `Frames.line`.
- `Cmd.copy` depends on the terminal. Some ignore it or ask first.

## Widgets

- `Table` shows at most 128 columns (`Table.max_columns`) and ignores the rest.
- Text made by a `ListSource` or `TableSource` is limited to 512 bytes per row or cell, unless it points at your own memory.
- `Tree` counts its selection in visible rows. Folding through its own methods keeps the selection on its node. Setting `expanded` yourself does not.
- Where two `Chart` series cross within a cell, the cell takes the color of the later one.
- `Block.join` connects borders of the same weight only.
- A frame can hold 128 different links.
- `TextArea` goes through its whole text once after `setText`, and moves all that follows the cursor on every edit. It suits files of a few megabytes.
- Undo keeps the last 500 steps.
- `Toast` holds five messages of 200 bytes each.
- `BigText` has the letters, digits and marks of ASCII only.
- `Markdown` shows quotes as plain paragraphs, without lists or code in them. It has no HTML, footnotes or reference links. A paragraph can have 256 changes of style, and a table 16 columns.
- `Markdown`, `CodeView`, `DiffView` and `JsonView` read their text from the start for each frame. They suit files up to a few megabytes.
- `JsonView` remembers 256 values that you opened or closed, and does not open more than 64 levels.
- `DiffView` colors each line on its own, so a string over several lines loses its color.
- `diff` gives up on the shortest result past 1000 changes, and shows the differing part as replaced.
- Marks in `Pager` point at rows, so they shift when the width changes.
- `syntax` has lexers for Zig, JSON and shell. You can add others.
- `Accordion` shows at most 64 sections, and `StatusBar` 32 segments per side.
- `ScrollView` draws from a `Buffer` you own and fill. Content that is costly to draw is drawn in full.
- A triple click does not select a line, and dragging after a double click does not go on by words.
- A `Select` or `MultiSelect` search holds 64 bytes.
- `Button` reacts to the press of the mouse, not the release.
- `FormOf` has one rule per field that takes time, and shows the same message whatever its check found.
- `TagInput` holds 32 tags and 1024 bytes, `MaskedInput` 64 characters and `PinInput` 12, all but the tags in ASCII.
- `PivotTable` shows 100 columns and `Kanban` 16. `PivotTable` adds up its sums on every frame, so give it figures that are already grouped.
- `DataGrid` edits the text of a cell, up to 512 bytes. Its undo knows cells by row, so it has to be forgotten when rows are added, removed or moved. A cell with a longer text ends it.
- A cell has room for two colors, so where three areas of an `AreaChart` meet in one, the lowest edge is left out. Braille lines of different series that share a cell take the color of the last.
- Charts are not interactive, except that `Treemap` has a selection. `CandlestickChart` looks back with `skip`.
- `Date` has no time zones, and `DatePicker` types dates as year, month and day only.
- `Agenda` shows 128 entries, and an entry ends at midnight.
- `PathInput` and `FileBrowser` read a folder while handling the key, unless they have a `reader`. A reader has one read at a time, so a drive that does not answer holds up the next folder. `~name` is not expanded, only `~`. `PathInput` offers up to 128 names.
- `Image` takes pixels, not image files, and draws two of them per cell. There is no kitty or sixel output.
- `QrCode` makes versions 1 to 10, for up to 271 bytes.
- `Pty` runs programs on Linux and macOS. On Windows it returns `error.Unsupported`, for lack of ConPTY.
- `Emulator` cuts rows when it gets narrower and does not wrap them again. It drops links and images, does not join emoji, and has tab stops at every eighth column only. It queues 4096 bytes of input, so `paste` refuses longer text.
- `TerminalPane` has no selection of its own to copy from.
- `GraphView` lays out 64 nodes and 128 edges, again on every frame. Lines may cross where a graph is dense.
- `GitGraph` draws 32 lanes, and follows them from the first commit on every frame.
- `MergeView` takes whole conflicts. It does not edit their text.
- Menus go six deep. `MenuBar` does not fold menus that do not fit in its row.
- `CommandPalette` looks at 256 commands, and at the first 256 bytes of a name. Its letters match without case in ASCII only.
- `NotificationCenter` holds 50 messages of 200 bytes, in memory only.
- `ViewStackOf` keeps 16 views, and `DockLayout` 16 panes.
- `SettingsView` shows up to 64 settings for a search.
- `ChatView` shows plain text, and measures every message on each frame. Keep to the last few hundred.
- `StreamingMarkdown` reads its last block again for each frame, so one very long table or code block stays costly while it grows.
- `ToolCallCard` cuts long lines and does not wrap them.
- `PromptComposer` remembers 100 prompts, in memory only.
- The hex code in `ColorPicker` is typed as a whole, not edited in place.

## Testing

- The terminal backend is only exercised by running the gallery and the examples. Everything above it is tested without a terminal.
- Mouse reporting has not been tried on the Windows console.
- CI does not run on macOS. The tests, including those of `Pty`, pass there when run by hand.
