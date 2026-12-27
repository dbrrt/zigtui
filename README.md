<pre align="center">
        _       __        _ 
 ____  (_)___ _/ /___  __(_)
/_  / / / __ `/ __/ / / / / 
 / /_/ / /_/ / /_/ /_/ / /  
/___/_/\__, /\__/\__,_/_/   
      /____/                
</pre>

<p align="center">
<b>zigtui is a terminal UI library for Zig.</b>
</p>

<p align="center">
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16.0" src="https://img.shields.io/badge/zig-0.16.0-f7a41d.svg" /></a>
</p>

<p align="center">
<a href="#install">Install</a> ·
<a href="#features">Features</a> ·
<a href="#widgets">Widgets</a> ·
<a href="#usage">Usage</a> ·
<a href="#build-from-source">Build from source</a> ·
<a href="#roadmap">Roadmap</a>
</p>

```zig
const std = @import("std");
const zui = @import("zui");

const Model = struct {
    count: i64 = 0,

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| {
                if (key.matches('q', .{})) return .quit;
                if (key.is(.up)) self.count += 1;
                if (key.is(.down)) self.count -= 1;
            },
            else => {},
        }
        return .none;
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        var buf: [64]u8 = undefined;
        const line = std.fmt.bufPrint(&buf, "count: {d}", .{self.count}) catch return;

        const block = zui.Block{ .title = " counter ", .borders = .rounded };
        block.render(frame.area, frame.buffer);

        const p = zui.Paragraph{ .content = line, .alignment = .center };
        p.render(block.innerArea(frame.area), frame.buffer);
    }
};

pub fn main(init: std.process.Init) !void {
    var model: Model = .{};
    try zui.run(Model, &model, .{
        .allocator = init.arena.allocator(),
        .io = init.io,
    });
}
```

## Install

Zig 0.16.0. Runs on Linux, macOS and Windows 10 1809 or newer.

```bash
zig fetch --save git+https://github.com/dbrrt/zigtui.git
```

```zig
const zui_dep = b.dependency("zui", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport("zui", zui_dep.module("zui"));
```

A checkout can use `.zui = .{ .path = "../zigtui" }` instead of a fetch.

## Features

- A frame writes only the cells that changed.
- `run` rejects a model missing `update` or `view` at compile time.
- Stateful widgets live on the model. `TextInput` and `TextArea` are the ones that allocate.
- `Harness` runs that model against an in-memory buffer.

## Widgets

| | | | |
| --- | --- | --- | --- |
| ![Block](docs/screenshots/block.png) | ![Paragraph](docs/screenshots/paragraph.png) | ![Clear](docs/screenshots/clear.png) | ![KeyHints](docs/screenshots/key_hints.png) |
| `Block` | `Paragraph` | `Clear` | `KeyHints` |
| ![List](docs/screenshots/list.png) | ![Table](docs/screenshots/table.png) | ![Tree](docs/screenshots/tree.png) | ![Tabs](docs/screenshots/tabs.png) |
| `List` | `Table` | `Tree` | `Tabs` |
| ![Scrollbar](docs/screenshots/scrollbar.png) | ![TextInput](docs/screenshots/text_input.png) | ![TextArea](docs/screenshots/text_area.png) | ![Select](docs/screenshots/select.png) |
| `Scrollbar` | `TextInput` | `TextArea` | `Select` |
| ![NumberInput](docs/screenshots/number_input.png) | ![Slider](docs/screenshots/slider.png) | ![Checkbox](docs/screenshots/checkbox.png) | ![RadioGroup](docs/screenshots/radio_group.png) |
| `NumberInput` | `Slider` | `Checkbox` | `RadioGroup` |
| ![MultiSelect](docs/screenshots/multi_select.png) | ![Switch](docs/screenshots/switch.png) | ![Button](docs/screenshots/button.png) | ![Field](docs/screenshots/field.png) |
| `MultiSelect` | `Switch` | `Button` | `Field` |
| ![Dialog](docs/screenshots/dialog.png) | ![Gauge](docs/screenshots/gauge.png) | ![LineGauge](docs/screenshots/line_gauge.png) | ![Sparkline](docs/screenshots/sparkline.png) |
| `Dialog` | `Gauge` | `LineGauge` | `Sparkline` |
| ![BarChart](docs/screenshots/bar_chart.png) | ![Chart](docs/screenshots/chart.png) | ![Canvas](docs/screenshots/canvas.png) | ![Spinner](docs/screenshots/spinner.png) |
| `BarChart` | `Chart` | `Canvas` | `Spinner` |
| ![KeyMenu](docs/screenshots/key_menu.png) | ![KeyValues](docs/screenshots/key_values.png) | ![Breadcrumbs](docs/screenshots/breadcrumbs.png) | ![Prompt](docs/screenshots/prompt.png) |
| `KeyMenu` | `KeyValues` | `Breadcrumbs` | `Prompt` |
| ![AnsiText](docs/screenshots/ansi_text.png) | ![Grid](docs/screenshots/grid.png) | ![Stack](docs/screenshots/stack.png) | ![ScrollView](docs/screenshots/scroll_view.png) |
| `AnsiText` | `Grid` | `Stack` | `ScrollView` |
| ![SplitPane](docs/screenshots/split_pane.png) | ![Collapsible](docs/screenshots/collapsible.png) | ![Accordion](docs/screenshots/accordion.png) | ![Card](docs/screenshots/card.png) |
| `SplitPane` | `Collapsible` | `Accordion` | `Card` |
| ![Divider](docs/screenshots/divider.png) | ![Drawer](docs/screenshots/drawer.png) | ![StatusBar](docs/screenshots/status_bar.png) | ![Link](docs/screenshots/link.png) |
| `Divider` | `Drawer` | `StatusBar` | `Link` |
| ![BigText](docs/screenshots/big_text.png) | ![Markdown](docs/screenshots/markdown.png) | ![CodeView](docs/screenshots/code_view.png) | ![DiffView](docs/screenshots/diff_view.png) |
| `BigText` | `Markdown` | `CodeView` | `DiffView` |
| ![JsonView](docs/screenshots/json_view.png) | ![HexView](docs/screenshots/hex_view.png) | ![LogView](docs/screenshots/log_view.png) | ![Pager](docs/screenshots/pager.png) |
| `JsonView` | `HexView` | `LogView` | `Pager` |
| ![Badge](docs/screenshots/badge.png) | ![Alert](docs/screenshots/alert.png) | ![Toast](docs/screenshots/toast.png) | ![Popover](docs/screenshots/popover.png) |
| `Badge` | `Alert` | `Toast` | `Popover` |
| ![Tooltip](docs/screenshots/tooltip.png) | ![ProgressGroup](docs/screenshots/progress_group.png) | ![Stepper](docs/screenshots/stepper.png) | ![Skeleton](docs/screenshots/skeleton.png) |
| `Tooltip` | `ProgressGroup` | `Stepper` | `Skeleton` |
| ![EmptyState](docs/screenshots/empty_state.png) | ![StatTile](docs/screenshots/stat_tile.png) | ![ComboBox](docs/screenshots/combo_box.png) | ![TagInput](docs/screenshots/tag_input.png) |
| `EmptyState` | `StatTile` | `ComboBox` | `TagInput` |
| ![MaskedInput](docs/screenshots/masked_input.png) | ![PinInput](docs/screenshots/pin_input.png) | ![SegmentedControl](docs/screenshots/segmented_control.png) | ![Rating](docs/screenshots/rating.png) |
| `MaskedInput` | `PinInput` | `SegmentedControl` | `Rating` |
| ![ColorPicker](docs/screenshots/color_picker.png) | ![TransferList](docs/screenshots/transfer_list.png) | ![KeyRecorder](docs/screenshots/key_recorder.png) | ![Form](docs/screenshots/form.png) |
| `ColorPicker` | `TransferList` | `KeyRecorder` | `Form` |
| ![Paginator](docs/screenshots/paginator.png) | ![FilterBar](docs/screenshots/filter_bar.png) | ![DataGrid](docs/screenshots/data_grid.png) | ![TreeTable](docs/screenshots/tree_table.png) |
| `Paginator` | `FilterBar` | `DataGrid` | `TreeTable` |
| ![GroupedTable](docs/screenshots/grouped_table.png) | ![PivotTable](docs/screenshots/pivot_table.png) | ![PropertyGrid](docs/screenshots/property_grid.png) | ![MasterDetail](docs/screenshots/master_detail.png) |
| `GroupedTable` | `PivotTable` | `PropertyGrid` | `MasterDetail` |
| ![Kanban](docs/screenshots/kanban.png) | ![Timeline](docs/screenshots/timeline.png) | ![AreaChart](docs/screenshots/area_chart.png) | ![ScatterPlot](docs/screenshots/scatter_plot.png) |
| `Kanban` | `Timeline` | `AreaChart` | `ScatterPlot` |
| ![Histogram](docs/screenshots/histogram.png) | ![Heatmap](docs/screenshots/heatmap.png) | ![BoxPlot](docs/screenshots/box_plot.png) | ![CandlestickChart](docs/screenshots/candlestick_chart.png) |
| `Histogram` | `Heatmap` | `BoxPlot` | `CandlestickChart` |
| ![PieChart](docs/screenshots/pie_chart.png) | ![RadarChart](docs/screenshots/radar_chart.png) | ![Treemap](docs/screenshots/treemap.png) | ![DialGauge](docs/screenshots/dial_gauge.png) |
| `PieChart` | `RadarChart` | `Treemap` | `DialGauge` |

## Usage

A widget is a value with `render(self, area: Rect, buf: *Buffer) void`.

`areas` divides a `Rect` into an array of them. Fixed lengths are satisfied first, then `.fill`, `.weight` and `.max` share the remainder. `splitInto` does the same for a number of slots known only at run time.

`Theme.apply` fills in the styles a widget left at their defaults. It goes by field name, so it works on your own widgets.

`Keymap` binds keys to named actions, and makes the hints for `KeyHints` and `KeyMenu` from the same table.

`Focus` holds the active index. Set each input's `focused` flag from it, then call `handleKey`. The method returns whether the field consumed the key.

Set `.mouse = true` in the `run` options to receive `.mouse` events: clicks, drags, and the wheel. Most terminals then select text only with Shift held.

`List`, `Table`, `Tree`, `Tabs`, `Scrollbar`, `Dialog`, and every input have a `handleMouse`. Pass it the event and the `Rect` the widget was drawn in. The method returns whether the widget consumed the event.

`List` and `Table` take plain strings, styled content, or a `source` that makes rows on demand. A long table then costs only what is on screen. `Table.applySort` sorts an index of the rows and leaves your data in place.

`Tree` loads children when a node first opens. `takeRequest` returns that node.

`AnsiText` draws program output in its own colors. Use it for logs. It can follow the end, mark matches, and keep links.

`Block` takes padding, a shadow, and titles on both edges. Blocks with `join` connect where their edges overlap. Split with `.overlap = 1` for that.

`Buffer.setLink` makes any drawn area a link, in terminals that support it.

`Markdown`, `CodeView`, `DiffView`, `JsonView`, `HexView`, `LogView` and `Pager` are for reading. `diff.unified` compares two texts for `DiffView`. `syntax.Language` is the interface to add a language of your own.

`Popover` and `Tooltip` place themselves next to an area and stay on screen. `Toast` needs `advance` on each tick for its messages to go away.

`FormOf` puts labels, focus, rules and submitting around your own inputs. Rules see the whole model, so they can compare fields. `ComboBox` and `TagInput` edit a `TextInput` that you own.

`DataGrid` never changes your data: it hands the new text to a function of yours, which stores it or says what is wrong. `FilterBar` takes a line such as `status:open price>10 -late` apart into terms that you match against your rows.

`Samples` keeps the last values of a series, ready for `Sparkline` or `Chart`.

`Grid` and `Stack` draw nothing. They give you the areas to render into. `Collapsible`, `Accordion`, `Card`, `Drawer` and `SplitPane` draw their frame, and `bodyArea` or `panes` says where your content goes.

Declare a `Msg` type on the model to get messages. `update` then takes `EventOf(Msg)` and returns `CmdOf(Msg)`: `.later` sends a message after a delay, `.start` runs a function in the background and sends its result, `.copy` fills the clipboard, and `.pause` suspends to the shell. `.all` combines several.

The `run` options turn on `.paste` and `.focus` events, mouse movement, and the kitty keyboard protocol. `.colors = .detect(init.environ_map)` follows what the terminal supports, and `NO_COLOR`.

`FocusOf` is `Focus` by field name, with clicks. `Layers` decides whether a popup or the view below it gets an event.

`Line` and `Text` hold styled `Span`s, and wrap across them.

`frame.setCursor` places the terminal cursor. `TextInput.cursorPosition` supplies the point.

`TextInput` and `TextArea` have selection, undo, and a clipboard. Pass `.paste` events to `paste`. After a key, return `.{ .copy = text }` with the text from `takeCopied` to fill the terminal's clipboard. `TextInput.entries` gives Up and Down a history.

`TextArea` can wrap lines and number them. Call `fit` with its area after each change.

`Select` and `MultiSelect` can be `searchable`.

`Prompt` draws a command line around a `TextInput`. `Prompt.complete` picks the suggestion.

`Select.render` draws the closed field. Call `renderPopup` last.

`testing.Harness` sends terminal bytes and checks the screen. `expectRender` compares one widget to text art.

## Build from source

Clone the repository. Tasks go through `build.zig`, which wires the `zui` module.

| Task | Description |
| --- | --- |
| `zig build` | Install the demo to `zig-out/bin` |
| `zig build run` | Run the demo. Needs a terminal. A pipe exits with `error.NotATerminal` |
| `zig build test` | Run the tests |
| `zig build -Doptimize=ReleaseFast` | Build the demo in release mode |
| `./zig-out/bin/zui --screenshot order` | Render one demo frame as text. Needs no terminal |

## Known gaps

[docs/GAPS.md](docs/GAPS.md) lists what is missing or only partly supported.

## Roadmap

The next 150 waves are planned in [docs/ROADMAP.md](docs/ROADMAP.md). 88 add a widget and 30 extend the existing ones. None of the widgets below has shipped yet.

| Phase | Planned widgets |
| --- | --- |
| Dates, files and media | `Calendar`, `DatePicker`, `TimePicker`, `DateRangePicker`, `Agenda`, `Clock`, `PathInput`, `FileBrowser`, `Image`, `QrCode` |
| Developer and operations tools | `StatusGrid`, `CoreMeters`, `GanttChart`, `TraceWaterfall`, `Flamegraph`, `GraphView`, `GitGraph`, `MergeView`, `TerminalPane` |
| App shells | `MenuBar`, `ContextMenu`, `CommandPalette`, `HelpOverlay`, `ViewStack`, `Wizard`, `NotificationCenter`, `SettingsView`, `ChatView`, `DockLayout` |
