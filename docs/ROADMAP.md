# Roadmap

160 waves in 17 phases. A wave is one commit, and related waves share a pull request. 92 waves add a widget, 36 extend the widgets that exist, and 32 work on the library underneath.

All of it is done but phase 17. 1.0 is the result of the first 150, and phases 16 and 17 came after it. [WIDGETS.md](WIDGETS.md) shows the widgets.

| Phase | Waves |
| --- | --- |
| 1. Groundwork (done) | 1-10 |
| 2. Runtime and text (done) | 11-20 |
| 3. Lists, tables and trees (done) | 21-30 |
| 4. Inputs (done) | 31-40 |
| 5. Display widgets (done) | 41-50 |
| 6. Containers (done) | 51-60 |
| 7. Text and documents (done) | 61-70 |
| 8. Feedback and status (done) | 71-80 |
| 9. Forms and pickers (done) | 81-90 |
| 10. Data views (done) | 91-100 |
| 11. Charts (done) | 101-110 |
| 12. Dates, files and media (done) | 111-120 |
| 13. Developer and operations tools (done) | 121-130 |
| 14. App shells (done) | 131-140 |
| 15. Toward 1.0 (done) | 141-150 |
| 16. Closing gaps (done) | 151-156 |
| 17. AI and agents (first four done) | 157-160 |

## How to read it

**Kind** is `new` for a new widget, `extend` for an existing one, and `core` for everything else.

**After** lists the waves that must land first. Waves that do not depend on each other can run in parallel. The numbers give the default order.

## When a wave is done

- Tests drive it through `Harness` or `expectRender`, including an empty area, a one-cell area, and wide characters.
- `render` does not allocate. A widget that needs storage takes the caller's buffer. An exception is argued in the pull request.
- It is a plain struct with `render`. If it takes input, it has `focused`, `handleKey` and `handleMouse`, and the handlers return whether they consumed the event.
- It is exported from `src/root.zig` and has a screenshot, an entry in `docs/WIDGETS.md` and a sample in `samples/samples.zig`, which puts it in the gallery.
- It adds no dependency.
- A limit that remains goes on the known gaps list.
- A breaking change says so in the pull request and shows the migration.

## 1. Groundwork

Merge what is in flight and give later waves one shared base.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 1 | core | Mouse merge | Merge `mouse-and-ansi-text`: `Event.mouse`, `RunOptions.mouse`, `AnsiText`, and `handleMouse` on `Table`, `Tabs`, `Scrollbar`, `Dialog`. |  |
| 2 | core | Windows merge | Rebase and merge `windows-backend`. It and the mouse branch both edit `terminal.zig`. | 1 |
| 3 | core | CI | Build, test and format check on Linux and Windows for every PR. | 2 |
| 4 | core | Known gaps | Bring back the gaps list that the README trim removed, as `docs/GAPS.md`. | 2 |
| 5 | core | Widget coverage check | Fail the tests when an exported widget has no screenshot or is not in the gallery. | 3 |
| 6 | core | Allocation-free split | `splitInto` writes rects to a caller's slice, so `view` can lay out without an allocator. `split` stays. |  |
| 7 | core | Layout constraints | Add `.max`, `.ratio` and weighted fill, plus a gap between slots. | 6 |
| 8 | core | Keymap | Named actions bound to keys, with conflict detection. One table drives both dispatch and help. |  |
| 9 | core | Theme | One struct of named styles (text, muted, accent, error, selection, border). Widgets accept it, and explicit styles win. |  |
| 10 | core | Viewport | One type for offset, cursor and page arithmetic, replacing the copies in `List`, `Table`, `Tree`, `MultiSelect` and `Select`. | 1 |

## 2. Runtime and text

Close the core gaps that new widgets would otherwise each work around.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 11 | core | Unicode widths | Generate the full width tables with a tool in `tools/`, replacing the hand-written ranges. |  |
| 12 | core | Grapheme clusters | Measure, move over and store whole clusters. `Cell` holds 4 bytes today, too few for joined emoji. | 11 |
| 13 | core | Rich text | `Line` and `Text` built from `Span`, with measuring, truncating and wrapping that keep styles. | 12 |
| 14 | core | Line breaking | CJK break rules and optional hyphenation in `text.wrap`. | 12 |
| 15 | core | Command union | `Cmd` becomes a tagged union: quit, timer, batch, and messages of the model's own type. |  |
| 16 | core | Background work | Run a task off the event loop and deliver its result to `update`. `Harness` can supply results by hand. | 15 |
| 17 | core | Resize and suspend | Resize on `SIGWINCH` instead of on the next poll. Ctrl+Z suspends and restores the screen. | 2 |
| 18 | core | Input protocols | Bracketed paste, focus in and out, and the kitty keyboard protocol, each opt-in. | 1 |
| 19 | core | Output protocols | Synchronized output, reduction of RGB to 256 or 16 colors, and `NO_COLOR`. | 2 |
| 20 | core | Focus and layers | Focus by name, focus by click, and a stack of layers that decides who gets input first. | 1 |

## 3. Lists, tables and trees

Make the selection widgets complete by keyboard and by mouse.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 21 | extend | `List` input | `focused`, `handleKey` and `handleMouse`, with paging and type-to-jump. `List` has none of them today. | 10 |
| 22 | extend | `List` items | Styled and multi-line items, section headings, disabled rows. | 13, 21 |
| 23 | extend | `Table` input | `focused` and `handleKey`, plus row, column and cell selection. | 10 |
| 24 | extend | `Table` sorting | Sort marker in the header, and a caller-owned row order so the data never moves. | 23 |
| 25 | extend | `Table` columns | Resize, hide, freeze and scroll columns sideways. | 7, 23 |
| 26 | extend | `Table` cells | Styled and wrapped cells, a footer row, and more than 16 columns through a caller's buffer. | 6, 13 |
| 27 | extend | Virtual rows | `List` and `Table` read rows through a callback, so a million rows cost one screenful. | 21, 23 |
| 28 | extend | `Tree` input | `focused`, `handleKey` and `handleMouse`, guide lines, and selection by node id so it survives folding. | 10 |
| 29 | extend | `Tree` loading | Load children on first expand, with a pending row. | 16, 28 |
| 30 | extend | `Tabs` and `Scrollbar` | Tabs that overflow, close, reorder and carry badges. Scrollbar arrows, sub-cell thumb and auto-hide. | 1 |

## 4. Inputs

Bring the form controls up to what people expect from an editor and a mouse.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 31 | extend | `TextInput` selection | Select by keyboard and mouse, move by word, copy and paste through the terminal clipboard (OSC 52). | 12, 18 |
| 32 | extend | `TextInput` history | Undo, redo and recall of earlier entries. | 31 |
| 33 | extend | `TextArea` editing | Selection, undo, clipboard and soft wrap, sharing code with `TextInput`. | 14, 32 |
| 34 | extend | `TextArea` gutter | Line numbers, line markers, auto-indent and tab width. | 33 |
| 35 | extend | `Select` search | Type to filter, option groups, and mouse on the field and the popup. | 10, 20 |
| 36 | extend | `MultiSelect` search | Filter, range select, limits on how many can be checked, and mouse. | 35 |
| 37 | extend | `NumberInput` formats | Decimals, thousands separators, a prefix, and mouse on the arrows. | 1 |
| 38 | extend | `Slider` ranges | Two thumbs, vertical layout, tick labels and dragging. | 1 |
| 39 | extend | Toggles | Mixed state for `Checkbox`, and disabled options and mouse for `Checkbox`, `RadioGroup` and `Switch`. | 1 |
| 40 | extend | `Button` and `Field` | Button variants, busy state and mouse. Field character count, warnings and label on the left or on top. | 1, 9 |

## 5. Display widgets

Give the remaining existing widgets the options that apps ask for first.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 41 | extend | `Block` | Titles on any edge, padding, shadow, and borders that join where blocks touch. | 13 |
| 42 | extend | `Paragraph` | Styled spans, sideways scrolling, and an ellipsis for cut lines. | 13, 14 |
| 43 | extend | `AnsiText` | Follow the tail, highlight matches and open OSC 8 links. | 1 |
| 44 | extend | `Dialog` and `Clear` | Any widget as the body, size to content, scrolling, and a dimmed backdrop. | 20 |
| 45 | extend | `Gauge` and `LineGauge` | Vertical, segmented and indeterminate modes, sub-cell fill and color thresholds. | 9 |
| 46 | extend | `Spinner` | More frame sets, elapsed time, and a success or failure end state. | 15 |
| 47 | extend | `Sparkline` | Several rows high, negative values, thresholds and a fixed-size ring of samples. | 9 |
| 48 | extend | `BarChart` | Grouped, stacked and negative bars, with a value axis. | 9 |
| 49 | extend | `Chart` and `Canvas` | Several series with axes, ticks and a legend. Circles, rectangles, fills and text on the canvas. | 9 |
| 50 | extend | Key and path widgets | `KeyHints` and `KeyMenu` read a keymap. `KeyValues` wraps, `Breadcrumbs` shortens and clicks, `Prompt` lists suggestions. | 8, 10 |

## 6. Containers

New widgets that hold other widgets.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 51 | new | `Grid` | Rows and columns with spans, returning a rect per area. | 7 |
| 52 | new | `Stack` | Children in a row or column with gap, wrap and alignment. | 7 |
| 53 | new | `ScrollView` | Any content larger than its area, drawn through a caller-owned buffer. | 10, 30 |
| 54 | new | `SplitPane` | Two panes with a divider moved by mouse or keys, with minimum sizes. | 1, 7 |
| 55 | new | `Collapsible` | A heading that shows or hides its body. | 1 |
| 56 | new | `Accordion` | A set of collapsible sections, one or many open. | 55 |
| 57 | new | `Card` | Header, body and footer slots inside a block. | 41 |
| 58 | new | `Divider` | A horizontal or vertical rule with an optional label. | 9 |
| 59 | new | `Drawer` | A panel that opens from any edge, over the content or beside it. | 20 |
| 60 | new | `StatusBar` | Left, center and right segments that drop by priority when space runs out. | 13 |

## 7. Text and documents

New widgets for reading.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 61 | new | `Link` | Clickable text, with OSC 8 where the terminal supports it. | 13, 20 |
| 62 | new | `BigText` | Large letters from block characters, with a built-in font. |  |
| 63 | new | `Markdown` | Headings, lists, tables, code and links, read-only. | 13, 61 |
| 64 | core | Highlighter | A small lexer interface that yields styled spans, with Zig, JSON and shell lexers. | 13 |
| 65 | new | `CodeView` | Highlighted source with line numbers and marked lines. | 34, 64 |
| 66 | new | `DiffView` | Unified and side-by-side diffs with changed words marked. | 65 |
| 67 | new | `JsonView` | Folding JSON with the path of the selected value. | 28, 64 |
| 68 | new | `HexView` | Offset, hex and text columns with a linked cursor. | 10 |
| 69 | new | `LogView` | Levels, filters, follow mode and a fixed-size ring of lines. | 27, 43 |
| 70 | new | `Pager` | Full-screen reading with search, marks and percentage. | 8, 53 |

## 8. Feedback and status

New widgets that tell the user what is happening.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 71 | new | `Badge` | A short colored label for counts and states. | 9 |
| 72 | new | `Alert` | An inline message with a level, a body and a dismiss key. | 9, 41 |
| 73 | new | `Toast` | Stacked messages in a corner that expire on a timer. | 15, 20 |
| 74 | new | `Popover` | Any content anchored to a rect, flipping to stay on screen. | 20 |
| 75 | new | `Tooltip` | Short help for the focused control. | 74 |
| 76 | new | `ProgressGroup` | Many labeled tasks with totals, rate and time left. | 45, 46 |
| 77 | new | `Stepper` | Numbered steps marked done, current, failed or pending. | 9 |
| 78 | new | `Skeleton` | Placeholder shapes while content loads. | 9 |
| 79 | new | `EmptyState` | Icon, message and action for a view with nothing in it. | 40 |
| 80 | new | `StatTile` | A large value with its label, change and sparkline. | 47, 62 |

## 9. Forms and pickers

New controls for entering data.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 81 | new | `ComboBox` | Free text with a filtered list of suggestions. | 31, 35 |
| 82 | new | `TagInput` | Several values entered as removable tags. | 31, 71 |
| 83 | new | `MaskedInput` | Text that follows a pattern, such as a phone number or an IP address. | 31 |
| 84 | new | `PinInput` | One box per character for codes, with paste. | 18 |
| 85 | new | `SegmentedControl` | One choice from a few, side by side. | 1 |
| 86 | new | `Rating` | A score set by keys or by click. | 1 |
| 87 | new | `ColorPicker` | Palette, RGB and hex entry with a preview. | 19, 38 |
| 88 | new | `TransferList` | Move items between two lists. | 36 |
| 89 | new | `KeyRecorder` | Capture a key chord and report conflicts. | 8, 18 |
| 90 | new | `Form` | Fields, validation rules, checks across fields, focus order and submit. | 20, 40 |

## 10. Data views

New widgets for records and their structure.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 91 | new | `Paginator` | Page numbers, page size and jump to page. | 1 |
| 92 | new | `FilterBar` | A query line parsed into field, operator and value terms. | 81, 82 |
| 93 | new | `DataGrid` | A table with cells that edit in place, validate and mark changes. | 26, 90 |
| 94 | new | `TreeTable` | A tree whose nodes have table columns. | 25, 28 |
| 95 | new | `GroupedTable` | Rows grouped under folding headings with subtotals. | 24, 55 |
| 96 | new | `PivotTable` | Row and column headings on two axes over values the caller has aggregated. | 95 |
| 97 | new | `PropertyGrid` | Names with an editor that suits each value's type. | 90, 93 |
| 98 | new | `MasterDetail` | A list beside the selected record, one pane at a time when narrow. | 21, 54 |
| 99 | new | `Kanban` | Columns of cards moved by keys or by dragging. | 53, 57 |
| 100 | new | `Timeline` | Dated events on a vertical line. | 13 |

## 11. Charts

New plots, sharing the axes and legend from the `Chart` wave.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 101 | new | `AreaChart` | Filled and stacked series. | 49 |
| 102 | new | `ScatterPlot` | Points by group, with marker shapes. | 49 |
| 103 | new | `Histogram` | Bins computed into a caller's buffer. | 48 |
| 104 | new | `Heatmap` | A colored matrix with a scale, including the calendar-year layout. | 19, 49 |
| 105 | new | `BoxPlot` | Median, quartiles and outliers per group. | 49 |
| 106 | new | `CandlestickChart` | Open, high, low and close, with volume below. | 49 |
| 107 | new | `PieChart` | Pie and donut with a legend. | 49 |
| 108 | new | `RadarChart` | Several measures on radial axes. | 49 |
| 109 | new | `Treemap` | Nested rectangles sized by value. | 49 |
| 110 | new | `DialGauge` | A value on an arc with colored zones. | 49 |

## 12. Dates, files and media

New widgets for things with a well-known shape.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 111 | new | `Calendar` | A month grid with marked days and a configurable first weekday. | 10 |
| 112 | new | `DatePicker` | A date field with a calendar popup. | 74, 83, 111 |
| 113 | new | `TimePicker` | Hours, minutes and seconds, 12 or 24 hour. | 37 |
| 114 | new | `DateRangePicker` | A start and an end, with presets. | 112 |
| 115 | new | `Agenda` | Day and week schedules with overlapping entries side by side. | 111 |
| 116 | new | `Clock` | Clock, stopwatch and countdown in large digits. | 15, 62 |
| 117 | new | `PathInput` | A path field that completes from the file system. | 16, 81 |
| 118 | new | `FileBrowser` | Browse, filter and pick files, with a preview slot. | 27, 54, 117 |
| 119 | new | `Image` | Pixels as half blocks. Kitty and sixel output only if it can keep to changed cells. | 19 |
| 120 | new | `QrCode` | Encode text and draw it at half-block size. |  |

## 13. Developer and operations tools (done)

New widgets for the dashboards that terminals are used for.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 121 | new | `StatusGrid` | One cell per host or check, colored by state. | 9 |
| 122 | new | `CoreMeters` | Many small meters in columns, as in htop. | 45 |
| 123 | new | `GanttChart` | Tasks on a time axis with dependencies. | 49, 53 |
| 124 | new | `TraceWaterfall` | Nested spans on a time axis, with the selected span's detail. | 94, 123 |
| 125 | new | `Flamegraph` | Stack samples, with zoom and search. | 49 |
| 126 | new | `GraphView` | A directed graph laid out in layers. | 49, 53 |
| 127 | new | `GitGraph` | Commit lanes beside the log. | 27 |
| 128 | new | `MergeView` | Three-way merge with a choice per conflict. | 66 |
| 129 | core | Terminal emulator | Parse a program's output into a cell grid with scrollback. | 12, 43 |
| 130 | new | `TerminalPane` | Run a program inside a pane, with input and resize. | 16, 17, 129 |

## 14. App shells (done)

New widgets for whole-app structure.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 131 | new | `MenuBar` | Pull-down menus with submenus and shortcuts. | 8, 74 |
| 132 | new | `ContextMenu` | A menu at the pointer or at the selection. | 131 |
| 133 | new | `CommandPalette` | Fuzzy search over the actions in the keymap. | 8, 81 |
| 134 | new | `HelpOverlay` | Every active binding, grouped, from the keymap. | 8, 44 |
| 135 | new | `ViewStack` | Push and pop screens, with breadcrumbs and focus restored on return. | 20, 50 |
| 136 | new | `Wizard` | A form in steps, with validation before each move. | 77, 90 |
| 137 | new | `NotificationCenter` | Past toasts, read and unread, with actions. | 59, 73 |
| 138 | new | `SettingsView` | Searchable settings grouped in sections. | 97, 98 |
| 139 | new | `ChatView` | Message bubbles, streamed text and a composer. | 33, 53, 63 |
| 140 | new | `DockLayout` | Panes that split, stack as tabs and save their arrangement. | 30, 54 |

## 15. Toward 1.0 (done)

Prove it, document it, and freeze the API.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 141 | core | Fuzzing | Random bytes into the event parser and random sizes into every widget. No panics, no writes outside the area. | 5 |
| 142 | core | Output benchmarks | Track bytes and time per frame in CI. An unchanged frame must stay near zero. | 3, 19 |
| 143 | core | Inline mode | Run in a few rows of the normal screen and leave the result in scrollback. | 17 |
| 144 | core | Accessible output | High contrast theme, ASCII-only symbols, reduced motion, and no state shown by color alone. | 9 |
| 145 | core | Right-to-left text | Bidirectional ordering in drawing and in cursor movement. | 12, 33 |
| 146 | core | Widget gallery | The demo becomes a searchable gallery of every widget, with its options live. | 97, 133 |
| 147 | core | Example apps | Three small apps under `examples/`: a log viewer, a file manager and a cluster dashboard. | 69, 118, 135 |
| 148 | core | API reference | Generated docs with one example per widget, compiled by the tests. | 5 |
| 149 | core | API review | One pass over names, defaults and method shapes across all widgets, with a migration guide. | 146, 147, 148 |
| 150 | core | 1.0 release | Tag 1.0, state the compatibility promise, and refresh the gaps list. | 141, 142, 144, 149 |

## 16. Closing gaps (done)

Take the gaps that get in the way most off the list, without breaking the 1.0 API.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 151 | extend | Double click | It selects a word in `TextInput` and `TextArea`. Mouse events count clicks. | 1 |
| 152 | extend | Large texts | `TextArea` keeps marks in its text, so that a key and a frame do not walk all of it. | 33 |
| 153 | extend | Undo in `DataGrid` | Saved cells go back through `commit`, in memory the caller gives. | 93 |
| 154 | extend | Folders in the background | `PathInput` and `FileBrowser` read in a task when they have a `FolderReader`. | 16, 117, 118 |
| 155 | extend | Home folder | `~` at the start of a path in `PathInput` and `FileBrowser`. | 117, 118 |
| 156 | extend | Rules that take time | `FormOf` runs a check in a task, for the value as it was, and submits once it is settled. | 16, 90 |

## 17. AI and agents

Widgets for apps that work with language models. They are in the namespace `zui.ai`, draw what the app gives them, and call no service. The first four are done.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 157 | new | `StreamingMarkdown` | Markdown that arrives in pieces, with incomplete markup closed or held back. | 63 |
| 158 | new | `ToolCallCard` | One call of a tool: its input, how it went and what came back. |  |
| 159 | new | `ApprovalPrompt` | Asks before something is done, and says when part of the request is out of sight. |  |
| 160 | new | `PromptComposer` | A box that grows, brings back what was sent and stops the agent. | 33 |

## Decisions to make on the way

| Wave | Question |
| --- | --- |
| 129 | It keeps a history of output, and only `TextInput` and `TextArea` may allocate. Settled: a ring of rows in memory the caller gives, as `LogView` does |
| 119 | Kitty and sixel images bypass the cell diff, which the constitution makes non-negotiable. Settled: `Image` draws half blocks only |
| 157, 160 | Only `TextInput` and `TextArea` may allocate. Settled: `StreamingMarkdown` and `PromptComposer` own their text too, since it grows without a limit known beforehand. Drawing them does not allocate |
| 130 | Windows needs ConPTY, a second implementation. Settled: Linux and macOS only for now, see the gaps |
