# Guide

## Drawing

A widget is a value with `render(self, area: Rect, buf: *Buffer) void`.

`areas` divides a `Rect` into an array of them. Fixed lengths are satisfied first, then `.fill`, `.weight` and `.max` share the remainder. `splitInto` does the same for a number of slots known only at run time.

`Grid` and `Stack` draw nothing. They give you the areas to render into. `Collapsible`, `Accordion`, `Card`, `Drawer` and `SplitPane` draw their frame, and `bodyArea` or `panes` says where your content goes.

`Theme.apply` fills in the styles a widget left at their defaults. It goes by field name, so it works on your own widgets.

`Line` and `Text` hold styled `Span`s, and wrap across them.

`Block` takes padding, a shadow, and titles on both edges. Blocks with `join` connect where their edges overlap. Split with `.overlap = 1` for that.

`Buffer.setLink` makes any drawn area a link, in terminals that support it.

## Input

`Keymap` binds keys to named actions, and makes the hints for `KeyHints` and `KeyMenu` from the same table.

`Focus` holds the active index. Set each input's `focused` flag from it, then call `handleKey`. The method returns whether the field consumed the key.

A widget that looks different with the focus starts without it. One that looks the same starts with it, so that keys work right away. `TextInput` and `TextArea` start with it too.

`FocusOf` is `Focus` by field name, with clicks. `Layers` decides whether a popup or the view below it gets an event.

Set `.mouse = true` in the `run` options to receive `.mouse` events: clicks, drags, and the wheel. Most terminals then select text only with Shift held.

`List`, `Table`, `Tree`, `Tabs`, `Scrollbar`, `Dialog`, and every input have a `handleMouse`. Pass it the event and the `Rect` the widget was drawn in. The method returns whether the widget consumed the event.

`MouseEvent.clicks` is 2 for a double click. In `TextInput` and `TextArea` that selects a word. In tests, `Harness.doubleClick` sends one.

`frame.setCursor` places the terminal cursor. `TextInput.cursorPosition` supplies the point.

The `run` options turn on `.paste` and `.focus` events, mouse movement, and the kitty keyboard protocol. `.colors = .detect(init.environ_map)` follows what the terminal supports, and `NO_COLOR`.

## Messages and commands

Declare a `Msg` type on the model to get messages. `update` then takes `EventOf(Msg)` and returns `CmdOf(Msg)`: `.later` sends a message after a delay, `.start` runs a function in the background and sends its result, `.copy` fills the clipboard, and `.pause` suspends to the shell. `.all` combines several.

## Lists and tables

`List` and `Table` take plain strings, styled content, or a `source` that makes rows on demand. A long table then costs only what is on screen. `Table.applySort` sorts an index of the rows and leaves your data in place.

`Tree` loads children when a node first opens. `takeRequest` returns that node.

`DataGrid` never changes your data: it hands the new text to a function of yours, which stores it or says what is wrong. Give it memory in `history` and Ctrl+Z takes back saved cells, through the same function. Call `forgetChanges` when rows are added, removed or moved. `FilterBar` takes a line such as `status:open price>10 -late` apart into terms that you match against your rows.

## Forms and text

`FormOf` puts labels, focus, rules and submitting around your own inputs. Rules see the whole model, so they can compare fields. A rule with a `value` is checked by a task of yours: `takeCheck` says when, `finishCheck` takes the answer, and `waiting` tells that a submit is held up by it. `ComboBox` and `TagInput` edit a `TextInput` that you own.

`TextInput` and `TextArea` have selection, undo, and a clipboard. Pass `.paste` events to `paste`. After a key, return `.{ .copy = text }` with the text from `takeCopied` to fill the terminal's clipboard. `TextInput.entries` gives Up and Down a history.

`TextArea` can wrap lines and number them. Call `fit` with its area after each change.

`Select` and `MultiSelect` can be `searchable`.

`Select.render` draws the closed field. Call `renderPopup` last.

`Prompt` draws a command line around a `TextInput`. `Prompt.complete` picks the suggestion.

## Dates and files

`Date` is a day without a time. `Date.fromTimestamp` makes one from the seconds since 1970, in UTC, so add the offset of your zone first. `DatePicker` draws in two parts, as `Select` does.

`FileBrowser` works in memory that you give it. After a key, `takePicked` returns the file that was chosen. `PathInput` completes with Tab, and leaves the key alone when there is nothing to complete.

Both read a folder while they handle the key. To keep a slow drive from holding up the app, give them a `reader`:

```zig
pub fn update(self: *Model, event: zui.EventOf(Msg)) zui.CmdOf(Msg) {
    switch (event) {
        .key => |key| _ = self.browser.handleKey(key, self.io, self.area),
        .message => self.browser.finishRead(),
        else => {},
    }
    return if (self.browser.takeRead()) |reader| .start(reader, readFolder) else .none;
}

fn readFolder(reader: *zui.FolderReader, io: std.Io) Msg {
    reader.read(io);
    return .folder_read;
}
```

Set `home` for paths that start with `~`. `PathInput` keeps the `~` in its text, and `expanded` gives the whole path.

`Clock.advance` takes the time since the last tick. `QrCode.init` works out the code, so keep the result instead of making it on every frame.

## Reading

`Markdown`, `CodeView`, `DiffView`, `JsonView`, `HexView`, `LogView` and `Pager` are for reading. `diff.unified` compares two texts for `DiffView`. `syntax.Language` is the interface to add a language of your own.

`AnsiText` draws program output in its own colors. Use it for logs. It can follow the end, mark matches, and keep links.

## Developer tools

`Merge.init` compares two texts with the one they come from. `MergeView` shows the result, keeps a choice for each conflict, and `write` gives the merged text.

`FlameFrame.fromFolded` reads the stacks that most profilers can write. `GitGraph` wants commits in the order of `git log --topo-order`.

`TerminalPane` shows an `Emulator`, which `Pty` connects to a program:

```zig
var pty: zui.Pty = try .spawn(.{
    .argv = &.{"bash"},
    .environ = init.minimal.environ,
    .size = emulator.size,
});
defer pty.deinit();

// On each tick, and after a key or mouse event:
_ = pty.pump(&emulator);
// When the layout changes:
if (pane.fit(area)) pty.resize(emulator.size);
```

`pty.exit_code` is set once the program has ended. `Emulator` also works alone, for recorded output.

## App shells

A `Keymap` also fills the help and the command palette:

```zig
var help_items: [64]zui.HelpItem = undefined;
var commands: [64]zui.Command = undefined;
self.help.items = keymap.help(&help_items);
self.palette.commands = keymap.commands(&commands);

if (self.palette.takeChosen()) |id| return self.run(@enumFromInt(id));
```

The storage must live as long as the widget uses it. `MenuBar` and `ContextMenu` return the `id` of what was chosen in the same way. Draw them after the rest of the frame.

`ViewStackOf` keeps the screens that are open and what had the focus on each. `Wizard` calls a function of yours before each step. `DockLayout.save` writes the arrangement of its panes as text, and `load` takes it back.

## AI and agents

The widgets in `zui.ai` draw what your app gives them. They call no service. Add each piece of an answer as it comes in:

```zig
try self.answer.append(piece);
self.answer.fit(area);
// Once there is no more:
try self.answer.finish();
```

`ApprovalPrompt.takeAnswer` and `PromptComposer.takeSent` return what the user decided or wrote, once.

## Inline mode

Set `RunOptions.inline_rows` to draw in a few rows of the normal screen instead of taking all of it. Return `.{ .print = line }` to put text above the frame, where it stays in the scrollback. The last frame stays behind too. `zig build example-install` shows it.

## Accessible output

```zig
try zui.run(Model, &model, .{
    .allocator = gpa,
    .io = io,
    .colors = .detect(init.environ_map),
    .symbols = .detect(init.environ_map),
    .reduced_motion = settings.reduced_motion,
});
```

- `ColorLevel.detect` turns colors off for `NO_COLOR`. No widget shows a state by color alone.
- `Symbols.ascii` draws lines, blocks and signs with ASCII.
- `reduced_motion` holds spinners and other animations still.
- `Theme.high_contrast` has a contrast of at least 7 to 1 on black.

Hebrew and Arabic text is drawn from right to left, and the cursor in `TextInput` and `TextArea` moves as it is shown. When you draw a line in several pieces, use `Buffer.setStored` and then `Buffer.orderLine`.

## Popups and charts

`Popover` and `Tooltip` place themselves next to an area and stay on screen. `Toast` needs `advance` on each tick for its messages to go away.

`Samples` keeps the last values of a series, ready for `Sparkline` or `Chart`.

`Chart.renderAxes` draws only the axes and returns the area inside, for a plot of your own.

## Testing

`testing.Harness` sends terminal bytes and checks the screen. `expectRender` compares one widget to text art.

The tests also draw every widget at 108 sizes and send it random input. Nothing may panic or draw outside its area. `samples/` has one sample per widget for this, and a new widget needs one.

## Versions

Versions follow [Semantic Versioning](https://semver.org/). Until 2.0, code that uses what `src/root.zig` exports keeps compiling and doing the same.

These may change in any 1.x release:

- New fields with a default, new functions, and new cases in `Event`, `Cmd` and `Constraint`. Add an `else` to a `switch` over them, and set fields by name.
- The exact look of a widget. Fix the version if you compare whole screens in your tests.
- The limits in [Known gaps](GAPS.md), upward.
- The Zig version. Each release names the one it needs. 1.0 needs Zig 0.16.

`samples/`, `tools/` and `examples/` are not part of the library.

[Moving to 1.0](MIGRATION.md) lists what changed before.

## Build from source

Clone the repository. Tasks go through `build.zig`, which wires the `zui` module.

| Task | Description |
| --- | --- |
| `zig build` | Install the gallery to `zig-out/bin` |
| `zig build run` | Browse every widget, change its options and read its code. Needs a terminal. A pipe exits with `error.NotATerminal` |
| `zig build test` | Run the tests |
| `zig build reference` | Write `docs/reference/` again, after a change to a widget |
| `zig build docs` | Write the reference of the whole library to `zig-out/docs`, as a website |
| `zig build site` | Write the [website](https://dbrrt.github.io/zigtui/) to `zig-out/site`, without the docs that OpenMint makes. `just site` adds them and serves it. A push to `main` publishes it |
| `zig build openmint` | Write the docs for [OpenMint](https://github.com/dbrrt/openmint) to `zig-out/openmint`. `omint dev zig-out/openmint` shows them |
| `zig build bench` | Bytes and time per frame, for every widget |
| `zig build example-install` | Progress in a few rows, without taking the whole screen |
| `zig build example-restaurant` | A point of sale with several pages |
| `zig build example-log_viewer -- app.log` | Follow a log file |
| `zig build example-file_manager` | Go through folders with a preview |
| `zig build example-cluster` | A dashboard with made up numbers |
| `zig build example-vscode` | A code editor with file navigation, tabs, search, outline, and command palette |
| `zig build -Doptimize=ReleaseFast` | Build the gallery in release mode |
| `./zig-out/bin/zui --screenshot Table` | Render the gallery at one widget as text. Needs no terminal |
