# Roadmap

810 waves in 82 phases. A wave is one commit, and related waves share a pull request. 708 waves add a widget, 56 extend the widgets that exist, and 46 work on the library underneath.

Phases 1 to 17 are done, phases 18 to 32 cover waves 161 to 310, and phases 33 to 82 plan 500 additional widgets across the root `zui` catalog and every domain namespace (`zui.charts`, `zui.ai`, `zui.code`, `zui.git`, `zui.dev`, `zui.ops`, `zui.db`, `zui.net`, `zui.sys`). 1.0 is the result of the first 150, and everything after it keeps the 1.0 API. [WIDGETS.md](WIDGETS.md) shows the widgets that have shipped.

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
| 17. AI and agents (done) | 157-160 |
| 18. Core and languages | 161-170 |
| 19. Closing widget gaps | 171-180 |
| 20. Interactive charts and editors | 181-190 |
| 21. Layout and controls | 191-200 |
| 22. Structured documents | 201-210 |
| 23. Statistical plots | 211-220 |
| 24. Agent workflows and evals | 221-230 |
| 25. Code intelligence | 231-240 |
| 26. Forge and code review | 241-250 |
| 27. Debugging and profiling | 251-260 |
| 28. Cloud and operations | 261-270 |
| 29. Databases and pipelines | 271-280 |
| 30. Networking and security | 281-290 |
| 31. Hardware and workspace | 291-300 |
| 32. Finance, media and verification | 301-310 |
| 33. Windowing and workspaces | 311-320 |
| 34. Menus and command surfaces | 321-330 |
| 35. Numeric and typed inputs | 331-340 |
| 36. Pickers and rule builders | 341-350 |
| 37. Matrices and hierarchies | 351-360 |
| 38. Schedules and time planning | 361-370 |
| 39. Prose and publishing | 371-380 |
| 40. Serialization and wire formats | 381-390 |
| 41. Status and telemetry strips | 391-400 |
| 42. Archives and file workflows | 401-410 |
| 43. Pixel, audio and media | 411-420 |
| 44. Knowledge, notes and tasks | 421-430 |
| 45. Messaging and presence | 431-440 |
| 46. Accessibility and localization | 441-450 |
| 47. Distribution and inference plots | 451-460 |
| 48. Relational and flow charts | 461-470 |
| 49. Signal and scientific plots | 471-480 |
| 50. Product and delivery analytics | 481-490 |
| 51. Market microstructure | 491-500 |
| 52. Portfolio and risk analytics | 501-510 |
| 53. Prompt and context engineering | 511-520 |
| 54. Multi-agent orchestration | 521-530 |
| 55. Retrieval and knowledge graphs | 531-540 |
| 56. Evaluation and red-teaming | 541-550 |
| 57. Model serving and fine-tuning | 551-560 |
| 58. Editor chrome and navigation | 561-570 |
| 59. Refactoring and static metrics | 571-580 |
| 60. Linting, docs and notebooks | 581-590 |
| 61. Packages and monorepos | 591-600 |
| 62. History and conflict workflows | 601-610 |
| 63. Code review and forge triage | 611-620 |
| 64. Releases and provenance | 621-630 |
| 65. Debugger execution views | 631-640 |
| 66. Compiler IR and verification | 641-650 |
| 67. Hardware counters and profiling | 651-660 |
| 68. Build caches and test suites | 661-670 |
| 69. Cluster and orchestrator views | 671-680 |
| 70. Incident response and chaos | 681-690 |
| 71. GitOps and progressive delivery | 691-700 |
| 72. IAM, compliance and FinOps | 701-710 |
| 73. Relational storage internals | 711-720 |
| 74. Distributed KV and search | 721-730 |
| 75. Streaming, ETL and lakehouse | 731-740 |
| 76. SQL workbench and data catalog | 741-750 |
| 77. Routing, VPN and wireless | 751-760 |
| 78. Edge, HTTP/3 and service mesh | 761-770 |
| 79. Threat detection and crypto | 771-780 |
| 80. OS internals and storage pools | 781-790 |
| 81. Power, desktop and peripherals | 791-800 |
| 82. Embedded, buses and robotics | 801-810 |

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

## 17. AI and agents (done)

Widgets for apps that work with language models. They are in the namespace `zui.ai`, draw what the app gives them, and call no service.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 157 | new | `StreamingMarkdown` | Markdown that arrives in pieces, with incomplete markup closed or held back. | 63 |
| 158 | new | `ToolCallCard` | One call of a tool: its input, how it went and what came back. |  |
| 159 | new | `ApprovalPrompt` | Asks before something is done, and says when part of the request is out of sight. |  |
| 160 | new | `PromptComposer` | A box that grows, brings back what was sent and stops the agent. | 33 |

## 18. Core and languages

Foundations underneath the widgets: more syntax lexers, palettes, Arabic shaping, sub-cell blocks, time math, cron schedules, motion, table export and headless VT round-trip tests.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 161 | core | Systems lexers | Lexers in `syntax` for C, Rust, Go and Python, with `Language.named` aliases. | 64 |
| 162 | core | Data and markup lexers | Lexers in `syntax` for SQL, TOML, YAML, Markdown and unified diffs. | 64 |
| 163 | core | Named themes | Built-in palettes on `Theme` (`nord`, `gruvbox`, `solarized_dark`, `solarized_light`, `catppuccin`, `dracula`, `tokyo_night`) and matching `syntax.Colors`. | 9, 64 |
| 164 | core | Arabic shaping | Contextual joining for Arabic letters in `bidi` and `Buffer.orderLine`, plus direction marks in `bidi.directionOf`. | 145 |
| 165 | core | Sub-cell blocks | Quadrant (`2x2`) and sextant (`2x3`) pixel drawing in `pixels`, with ASCII fallbacks in `Symbols`. | 19, 144 |
| 166 | core | Time and durations | `Time`, `DateTime` and `Duration` beside `Date`: parsing, arithmetic and relative text. | 111 |
| 167 | core | Cron schedules | Five-field cron parser and next-run calculation over `DateTime`, without allocating. | 166 |
| 168 | core | Tweening and springs | Easing curves, `Tween` and damped `Spring` steps driven by ticks, snapping immediately under reduced motion. | 15, 144 |
| 169 | core | Table text export | Write `Table` and `TableSource` rows as CSV, TSV or Markdown tables into any `std.Io.Writer`. | 26 |
| 170 | core | Headless VT tests | Drive `Renderer` output through `Emulator` in tests, exercising the escape-sequence layer without a terminal. | 19, 129 |

## 19. Closing widget gaps

Remove limits from `docs/GAPS.md` across editors, Markdown, terminal panes and app shells without breaking the 1.0 API.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 171 | extend | Triple click and word drag | Triple click selects a line, and dragging after double or triple click extends by words or lines in `TextInput`, `TextArea` and `CodeEditor`. | 151 |
| 172 | extend | Button release | Optional fire-on-release for `Button`, canceling when the pointer leaves before release. | 40 |
| 173 | extend | `Emulator` links and tabs | Keep OSC 8 links per cell, honor `HTS` and `TBC` custom tab stops, and stream large `paste` text in chunks. | 129 |
| 174 | extend | `TerminalPane` copy mode | Keyboard and mouse selection, scrollback search and OSC 52 copy in `TerminalPane`. | 31, 130, 173 |
| 175 | extend | `Markdown` blocks and alerts | Lists and code inside blockquotes, `[!NOTE]` callout blocks and footnotes in `Markdown` and `StreamingMarkdown`. | 63, 157 |
| 176 | extend | Incremental `StreamingMarkdown` | Cache settled blocks so a long final table or fence does not re-read earlier blocks on every frame. | 157, 175 |
| 177 | extend | Rich `ChatView` | Optional Markdown rendering per message, message selection and cached heights in `ChatView`. | 63, 139 |
| 178 | extend | Multiline state in diffs | Carry `syntax` multiline state across hunks and scrolled offsets in `CodeView` and `DiffView`. | 65, 66, 161 |
| 179 | extend | Unicode `CommandPalette` | Case folding beyond ASCII and optional caller-supplied scratch slices past 256 commands. | 12, 133 |
| 180 | extend | Shell overflow and storage | An overflow menu on `MenuBar` when narrow, and caller slices past fixed caps in `ViewStackOf`, `DockLayout` and `SettingsView`. | 131, 135, 138, 140 |

## 20. Interactive charts and editors

Add inspection, anchors, folding and richer editing to existing charts, grids and views.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 181 | extend | Chart crosshair | Keyboard and mouse cursor readout on `Chart`, `AreaChart`, `BarChart` and `CandlestickChart`. | 48, 49, 101, 106 |
| 182 | extend | Mixed-weight `Block.join` | Join light, heavy and double borders cleanly where blocks of different weights meet. | 41 |
| 183 | extend | `Pager` byte marks | Anchor bookmarks to byte offsets rather than wrapped rows so they survive a resize. | 70 |
| 184 | extend | `ToolCallCard` wrap and fold | Soft wrap for long lines and separately collapsible input and output sections. | 158 |
| 185 | extend | `ColorPicker` hex and HSL | Edit hex digits in place and switch sliders between RGB and HSL. | 87 |
| 186 | extend | `MergeView` inline edit | Edit the resolved text of a conflict directly inside `MergeView`. | 33, 128 |
| 187 | extend | `CodeEditor` brackets and cursors | Matching-bracket highlight, auto-closing pairs and extra cursors on the next match. | 34, 171 |
| 188 | extend | `DataGrid` range and clipboard | Rectangular cell ranges, TSV copy and paste, and fill-down across selected rows. | 93, 153, 169 |
| 189 | extend | `BigText` fonts and Latin-1 | Compact three-row and slant built-in fonts plus accented Latin letters. | 62 |
| 190 | extend | `QrCode` capacity and quadrants | Encode up to version 20 and draw four modules per cell with quadrant blocks. | 120, 165 |

## 21. Layout and controls

New general-purpose containers, banners, pills and inputs at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 191 | new | `Carousel` | Paged cards or slides with dot indicators, arrow keys and mouse paging. | 57, 168 |
| 192 | new | `Masonry` | Variable-height cards packed across columns into caller-owned rects. | 7, 57 |
| 193 | new | `ResizableBox` | A pane with draggable edges and corner handle, clamped between minimum and maximum sizes. | 1, 41 |
| 194 | new | `Banner` | A full-width top strip for announcements, mode warnings or maintenance notices with an action. | 40, 72 |
| 195 | new | `Callout` | A titled note, tip, warning or danger block with an icon rail and wrapped rich text. | 13, 41 |
| 196 | new | `ChipList` | Selectable, toggleable and removable filter pills that wrap across rows. | 52, 71 |
| 197 | new | `AvatarGroup` | Initials or status monogram tiles with an `+N` overflow badge. | 71 |
| 198 | new | `ShortcutBar` | Function-key or chord strip (`F1 Help  F2 Rename`) at the bottom of a screen, clickable by mouse. | 8, 50 |
| 199 | new | `DurationInput` | Editable days, hours, minutes and seconds segments with arrow steps and direct typing. | 37, 166 |
| 200 | new | `RichEditor` | Lightweight Markdown prose editor with inline emphasis coloring and list continuation. | 33, 63 |

## 22. Structured documents

New widgets for viewing, comparing and editing structured files and records.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 201 | new | `CsvView` | Delimited-text viewer with inferred column widths, sticky header and number alignment. | 26, 169 |
| 202 | new | `YamlView` | Folding YAML and TOML tree with key path breadcrumbs and typed scalar colors. | 28, 67, 162 |
| 203 | new | `XmlView` | Collapsible XML and HTML element tree with inline attributes and path bar. | 28, 64 |
| 204 | new | `IniEditor` | Sectioned key-value configuration editor that preserves comments and marks unsaved keys. | 93, 97 |
| 205 | new | `JsonDiff` | Structural comparison of two JSON values by path, showing added, removed and changed keys. | 66, 67 |
| 206 | new | `SchemaView` | Nested field types, required markers, defaults and descriptions for JSON Schema or API payloads. | 67, 94 |
| 207 | new | `InspectorPane` | Tabbed detail sidebar pairing properties, raw payload and recent events for a selected record. | 30, 97 |
| 208 | new | `FacetFilter` | Collapsible attribute groups with value counts and multi-select checkboxes. | 36, 55 |
| 209 | new | `OutlineView` | Document heading tree with depth bars, section sizes and active-section marker. | 28, 63 |
| 210 | new | `ComparisonTable` | Side-by-side option matrix with sticky attribute labels, checkmarks and highlighted column. | 25, 26 |

## 23. Statistical plots

New analytical charts in `zui.charts`, sharing axes, legends and sub-cell drawing.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 211 | new | `ViolinPlot` | Mirrored density curves with median and quartile ticks per group. | 49, 105 |
| 212 | new | `ContourPlot` | Isolines and shaded bands over a two-dimensional scalar grid. | 49, 104, 165 |
| 213 | new | `VectorField` | Direction arrows and magnitude shading across a two-dimensional grid. | 49 |
| 214 | new | `ParallelCoords` | Multi-attribute records drawn across normalized vertical axes with range filters. | 49, 181 |
| 215 | new | `MarimekkoChart` | Variable-width stacked columns where both width and height carry share. | 48, 165 |
| 216 | new | `SunburstChart` | Concentric hierarchical rings with drill-in selection and legend. | 107, 109 |
| 217 | new | `IcicleChart` | Top-down rectangular partition tree for hierarchies and size breakdowns. | 109, 125 |
| 218 | new | `ChordMatrix` | Directed flow totals between categories as a weighted matrix with row and column bars. | 104, 110 |
| 219 | new | `ControlChart` | Time series with mean, upper and lower control limits and out-of-bounds points marked. | 49, 181 |
| 220 | new | `RocCurve` | True-positive against false-positive rate with diagonal baseline, area readout and threshold cursor. | 49, 181 |

## 24. Agent workflows and evals

New widgets in `zui.ai` for multi-agent orchestration, traces, schemas, sandboxes and evaluation sets.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 221 | new | `SubagentBoard` | Parallel worker lanes showing each subagent's task, active tool, token use and state. | 99, 158 |
| 222 | new | `TraceTimeline` | Model turn waterfall splitting queue wait, time to first token, reasoning, tools and streaming. | 124, 158 |
| 223 | new | `PromptDiff` | Side-by-side prompt revision diff highlighting template variables and token count change. | 66, 160 |
| 224 | new | `StructuredOutput` | Live structured-response view matching fields against an expected schema as they arrive. | 67, 157, 206 |
| 225 | new | `FewShotList` | Curated input and output example pairs for prompts with enable switches and token counts. | 22, 160 |
| 226 | new | `ToolCatalog` | Searchable list of registered tools, parameter summaries, permission policy and enable toggles. | 39, 158 |
| 227 | new | `HandoffCard` | Delegation card showing source agent, target agent, passed context and returned answer. | 57, 158 |
| 228 | new | `SandboxMonitor` | Agent sandbox status with command history, touched paths, network policy and stop action. | 130, 159 |
| 229 | new | `DatasetViewer` | Paginated prompt, output, reference and score rows for evaluation and fine-tuning sets. | 26, 91 |
| 230 | new | `EmbeddingPlot` | Two-dimensional scatter of embedding clusters with nearest-neighbor sidebar and query pin. | 102, 181 |

## 25. Code intelligence

New widgets in `zui.code` for type navigation, syntax trees, macro expansion and workspace buffers.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 231 | new | `TypeHierarchy` | Supertypes and subtypes tree with file locations and jump request. | 28, 65 |
| 232 | new | `ReferencesView` | Symbol usages grouped into declarations, reads and writes with inline source preview. | 65, 95 |
| 233 | new | `AstViewer` | Syntax tree explorer linked to source byte ranges and node kinds. | 28, 65 |
| 234 | new | `InlayPreview` | Source code view with toggleable inferred types, parameter names and comptime values. | 65, 161 |
| 235 | new | `MacroExpansion` | Split or stacked pane comparing a macro or comptime call site with its expanded code. | 54, 65 |
| 236 | new | `SnippetPicker` | Filterable code templates with tab-stop placeholders marked in a live preview. | 65, 81 |
| 237 | new | `ProblemSummary` | Folder-by-folder error, warning and hint counts with severity filter toggles. | 71, 94 |
| 238 | new | `SymbolBreadcrumb` | File, container and symbol path bar with a sibling picker popup at each step. | 50, 74 |
| 239 | new | `DependencyGraph` | Module import adjacency view with cycle detection and shortest-cycle highlight. | 104, 126 |
| 240 | new | `WorkspaceBuffers` | Open buffers list with dirty indicators, pinned tabs, recent-use order and close or split keys. | 22, 30 |

## 26. Forge and code review

New widgets in `zui.git` for pull requests, issues, reflogs, bisection and release notes.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 241 | new | `PullRequestCard` | Pull request header with status, reviewers, check rollup, merge readiness and target branch. | 57, 71 |
| 242 | new | `PullRequestList` | Filterable pull request inbox showing draft state, review decision, diff size and age. | 26, 241 |
| 243 | new | `IssueBoard` | Issue list and summary pane with labels, milestone progress, assignees and linked branches. | 71, 98 |
| 244 | new | `ReflogView` | Chronological HEAD movement table (`commit`, `rebase`, `checkout`, `reset`) with restore request. | 26, 127 |
| 245 | new | `BisectLog` | Binary-search progress bar, remaining commits estimate, tested log and good/bad/skip actions. | 77, 127 |
| 246 | new | `SubmoduleList` | Nested repositories with pinned commit, dirty flag, ahead/behind counts and sync state. | 26 |
| 247 | new | `CherryPickQueue` | Ordered commits queued to apply, with conflict state and continue, skip or abort actions. | 22, 128 |
| 248 | new | `CommitDetail` | Commit metadata card with signature verification badge, trailers and changed-file stats. | 57, 66 |
| 249 | new | `CodeOwnersView` | Path rule table showing matched owner teams and required approvals for changed files. | 26 |
| 250 | new | `ReleaseNotes` | Categorized changelog view grouping commits by conventional type and highlighting breaking changes. | 63, 95 |

## 27. Debugging and profiling

New widgets in `zui.dev` for memory layout, binary formats, build graphs, fuzzers and sanitizers.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 251 | new | `HeapProfile` | Allocation call sites ranked by live bytes, peak bytes, allocation count and growth sparkline. | 26, 47 |
| 252 | new | `SyscallTrace` | Live system-call log with arguments, return error highlighting and duration bar. | 69 |
| 253 | new | `ElfInspector` | Binary sections, segments and symbol size table for ELF, Mach-O and PE objects. | 26, 68 |
| 254 | new | `StructLayout` | Struct fields drawn to byte scale with offsets, alignment padding holes and cache-line marks. | 41, 68 |
| 255 | new | `BitfieldView` | Register bit breakdown showing named bit slices, binary cells, hex value and decoded enum names. | 68 |
| 256 | new | `CoreDumpCard` | Crash overview with signal, faulting address, panic reason, thread id and top stack frames. | 57, 72 |
| 257 | new | `BuildGraph` | Build target timeline showing critical path, cache hits and active compiler worker slots. | 123 |
| 258 | new | `FuzzDashboard` | Fuzzer status tile set: executions per second, edge coverage, corpus size and unique crashes. | 47, 80 |
| 259 | new | `SanitizerReport` | Sanitizer finding pane pairing bad access, shadow memory legend and allocation/free stacks. | 65, 72 |
| 260 | new | `ArtifactSizes` | Binary and section size comparison against a baseline with delta percentages and budget gauge. | 45, 94 |

## 28. Cloud and operations

New widgets in `zui.ops` for cluster workloads, routing, infrastructure plans, runbooks and spend.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 261 | new | `PodMatrix` | Pods grouped by namespace or node, colored by phase, readiness and restart count. | 95, 121 |
| 262 | new | `IngressRoutes` | Host and path routing table mapping rules to backend services, TLS certificates and weights. | 26 |
| 263 | new | `HelmReleases` | Deployed chart releases with revision, app version, drift flag and rollback picker. | 26 |
| 264 | new | `TerraformPlan` | Resource change tree grouped into create, update, replace and destroy actions with attribute diffs. | 28, 66 |
| 265 | new | `SloMatrix` | Service-level objectives table showing attainment window, burn-rate multiples and alert state. | 26, 45 |
| 266 | new | `RunbookView` | Step-by-step operational runbook with check states, runnable command blocks and timestamps. | 63, 77 |
| 267 | new | `AuditTrail` | Administrative event stream with actor, action, target resource, source IP and expandable diff. | 69, 100 |
| 268 | new | `BackupStatus` | Backup targets with schedule, recovery-point age, snapshot count, size and verify result. | 26, 166 |
| 269 | new | `RegionMap` | Multi-region health and latency matrix across cloud zones with active traffic and failover markers. | 121 |
| 270 | new | `CostBreakdown` | Spend by service and environment with month-to-date against forecast bars and spike warnings. | 48, 95 |

## 29. Databases and pipelines

New widgets in `zui.db` for entity diagrams, stream partitions, object stores, lineage and query stats.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 271 | new | `ErDiagram` | Schema tables drawn as boxes with primary and foreign keys and relation connectors. | 41, 126 |
| 272 | new | `PartitionMap` | Shards or stream partitions colored by leader node, lag, throughput and size skew. | 26, 121 |
| 273 | new | `ConsumerGroups` | Stream consumer groups with member count, assigned partitions, lag bars and rebalance state. | 26, 45 |
| 274 | new | `BucketBrowser` | Object-storage prefix browser showing key, storage class, ETag, size and modified time. | 26, 118 |
| 275 | new | `DeadLetterQueue` | Failed messages table with error summary, retry count, payload preview and replay or purge keys. | 26, 98 |
| 276 | new | `DataLineage` | Upstream tables to downstream models and reports laid out in left-to-right columns. | 126 |
| 277 | new | `VacuumMonitor` | Table dead-tuple ratio, bloat estimate, vacuum progress bar and last analyze age. | 26, 45 |
| 278 | new | `ConnectionForm` | Database connection profile form with driver, host, port, TLS mode, tunnel toggle and masked secret. | 83, 90 |
| 279 | new | `ResultStats` | Query execution summary bar: rows returned, bytes scanned, cache hits and elapsed breakdown. | 57, 80 |
| 280 | new | `TimeSeriesInspector` | Metric series and label cardinality browser with retention tier, sample rate and mini plot. | 47, 97 |

## 30. Networking and security

New widgets in `zui.net` for packet captures, tokens, proxies, gRPC, TLS handshakes and advisories.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 281 | new | `PacketView` | Three-part packet capture view: packet list, folding protocol layers and linked hex bytes. | 26, 28, 68 |
| 282 | new | `JwtInspector` | Decoded token header, claims table, expiry countdown and signature status badge. | 67, 71, 166 |
| 283 | new | `PortMatrix` | Host and port scan grid colored by open, closed or filtered state with service banner. | 26, 121 |
| 284 | new | `ProxyUpstreams` | Reverse-proxy backend pool showing active requests, health streak, weight and latency. | 26, 45 |
| 285 | new | `CorsMatrix` | Cross-origin policy table checking origins, methods, headers and credentials against preflight rules. | 26 |
| 286 | new | `RateLimitMeter` | Token-bucket and sliding-window quota bars with reset timer and throttled caller count. | 45, 166 |
| 287 | new | `SshSessions` | Active SSH connections and port forwards with cipher, bytes transferred, latency and close key. | 26 |
| 288 | new | `GrpcInspector` | Service and method browser with streaming badges, status code and structured message fields. | 28, 98 |
| 289 | new | `VulnerabilityList` | Security advisories ranked by severity and CVSS score with package path and fixed version. | 26, 71 |
| 290 | new | `TlsHandshake` | Stepwise TLS negotiation view showing version, cipher suite, ALPN choice and certificate chain. | 77, 100 |

## 31. Hardware and workspace

New widgets in `zui.sys` for GPUs, descriptors, kernel logs, cgroups, storage health and multiplexers.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 291 | new | `GpuMeters` | GPU compute, VRAM, power, temperature and fan gauges above a per-process VRAM list. | 45, 122 |
| 292 | new | `OpenFilesList` | Open file descriptor table filterable by process, descriptor type (`REG`, `IPv4`, `UNIX`, `PIPE`) and mode. | 26 |
| 293 | new | `KernelLog` | Kernel ring buffer view with subsystem tags, severity filter and boot-offset or wall timestamps. | 69, 166 |
| 294 | new | `CgroupTree` | Control-group hierarchy with CPU share, memory usage against limit and OOM event counts. | 45, 94 |
| 295 | new | `NumaTopology` | CPU sockets, NUMA node memory bars, core affinity masks and inter-node distance table. | 104, 122 |
| 296 | new | `UsbTree` | Bus, hub and device tree with vendor:product IDs, bound driver and negotiated link speed. | 28, 94 |
| 297 | new | `SmartHealth` | Drive S.M.A.R.T. attributes table with wear gauge, temperature, power-on hours and pre-fail flags. | 26, 45 |
| 298 | new | `SystemdUnitCard` | Service unit detail card with active state, drop-in paths, dependencies, restarts and journal tail. | 57, 69 |
| 299 | new | `AudioMixer` | Multi-channel level meters with peak hold, mute and solo toggles and vertical faders. | 38, 45 |
| 300 | new | `MuxBar` | Terminal multiplexer session and window bar with zoom, bell, activity and prefix-key indicators. | 30, 60 |

## 32. Finance, media and verification

Market depth, audio/music timelines, schedule builders and whole-library verification across all 310 waves.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 301 | new | `OrderBook` | Bid and ask price ladder in `zui.charts` with cumulative depth bars and spread row. | 45, 106 |
| 302 | new | `TickerTape` | Multi-symbol quote strip in `zui.charts` with direction arrows, percent change and sparklines. | 47, 80 |
| 303 | new | `Waveform` | Audio amplitude envelope drawn with sub-cell blocks, playhead line and named region markers. | 49, 165 |
| 304 | new | `PianoRoll` | Pitch-by-beat note grid with velocity shading, bar lines and playhead cursor. | 49, 104 |
| 305 | new | `StopwatchLap` | Lap and split timer view with fastest and slowest lap highlights and pace delta column. | 26, 116, 166 |
| 306 | new | `CronBuilder` | Five-field cron schedule editor with plain-English summary and next five run timestamps. | 35, 167 |
| 307 | core | Event recording and replay | Capture timestamped event streams in `run` and replay them deterministically in `Harness`. | 15, 170 |
| 308 | core | Domain example apps | Three full apps under `examples/`: an AI coding agent UI, a Git review client and a SQL workbench. | 157, 162, 241, 271 |
| 309 | core | Zero-allocation and frame audit | Allocation-free proof across every widget `render` and frame-time regression checks for the full catalog. | 142, 306 |
| 310 | core | Post-300 API and gaps review | Audit field names, keyboard conventions, `Theme` roles, reference docs and `docs/GAPS.md` across all 310 waves. | 307, 308, 309 |

## 33. Windowing and workspaces

New layout and windowing containers at the root of `zui` for tiling shells, floating panes and responsive terminal workspaces.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 311 | new | `TileManager` | Binary-space and master-stack tiling layout returning pane rects with keyboard swap and zoom. | 7, 54 |
| 312 | new | `FloatingWindow` | Movable, z-ordered window chrome with title bar buttons, focus border and drag-to-move. | 20, 41 |
| 313 | new | `TabDock` | Tabbed panel group with split-to-edge drop zones and close or detach requests. | 30, 140 |
| 314 | new | `RibbonBar` | Tabbed command strip grouping labeled actions and compact toggles into titled sections. | 30, 40 |
| 315 | new | `SidebarNav` | Collapsible icon-and-label navigation rail with nested sections and unread counters. | 22, 55 |
| 316 | new | `MinimapScroll` | Scaled overview strip beside any tall viewport with a draggable visible-window frame. | 30, 53 |
| 317 | new | `AspectFrame` | Container that centers a fixed aspect-ratio inner rect inside variable terminal cells. | 7 |
| 318 | new | `WrapFlow` | Inline flow container that packs variable-width child rects across wrapped rows. | 7, 52 |
| 319 | new | `AnchorPane` | Edge-pinned layout anchoring sub-rects to corners, margins or a target rect. | 7, 74 |
| 320 | new | `SnapGrid` | Snap-to-cell dashboard canvas where cards resize and move along coarse grid coordinates. | 51, 57 |

## 34. Menus and command surfaces

New navigation, command discovery and guided-onboarding surfaces at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 321 | new | `MegaMenu` | Multi-column dropdown panel grouping categorized commands with descriptions and shortcuts. | 74, 131 |
| 322 | new | `RadialMenu` | Eight-direction compass action picker triggered around a cursor cell by arrow keys or mouse. | 20, 74 |
| 323 | new | `ActionSheet` | Bottom-anchored modal choice list with destructive action styling and cancel row. | 44, 132 |
| 324 | new | `JumpList` | Single-stroke hint labels overlaid on target rects for keyboard-only spatial jumping. | 8, 20 |
| 325 | new | `RecentPicker` | Fuzzy-filtered MRU items list with pinned favorites, timestamps and remove key. | 22, 133 |
| 326 | new | `BookmarkBar` | Horizontal strip of saved locations with folder popovers and keyboard slot shortcuts. | 50, 74 |
| 327 | new | `StepperBar` | Compact horizontal progress trail with clickable completed stages and validation badges. | 71, 77 |
| 328 | new | `TourPopover` | Coach-mark callout anchored to a target rect with step counter, next/back and skip. | 74, 136 |
| 329 | new | `QuickJump` | Two-stage category-then-target launcher bar with live breadcrumb tokens. | 50, 133 |
| 330 | new | `HistoryBar` | Back/forward navigation trail with dropdown branch history and position indicator. | 50, 74 |

## 35. Numeric and typed inputs

New domain-aware scalar and structured single-line inputs at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 331 | new | `CurrencyInput` | Fixed-point money field with currency code selector, minor-unit precision and sign guard. | 37, 83 |
| 332 | new | `UnitInput` | Numeric entry paired with convertible unit suffixes (`ms`/`s`, `KiB`/`MiB`, `%`/`px`). | 35, 37 |
| 333 | new | `PercentSlider` | Ratio bar input supporting fine/coarse step keys, basis-point readout and target tick. | 38 |
| 334 | new | `AngleDial` | Degree and radian rotary input (`0..360`) with compass octant glyph and wraparound stepping. | 37, 110 |
| 335 | new | `CoordinateInput` | Paired X/Y or latitude/longitude numeric fields with bounds checking and paste parsing. | 37, 83 |
| 336 | new | `IpAddressInput` | Segmented IPv4 and IPv6 address editor with octet clamping and compressed `::` validation. | 31, 83 |
| 337 | new | `CidrInput` | Network prefix input computing subnet mask, host range and address count live. | 336 |
| 338 | new | `SemverInput` | Major, minor, patch and pre-release version field with bump shortcuts (`M`, `m`, `p`). | 31, 37 |
| 339 | new | `SlugInput` | Identifier input normalizing spaces and punctuation into kebab-case or snake_case live. | 31 |
| 340 | new | `CronInput` | Inline five-segment cron expression box with per-field syntax highlighting and error span. | 31, 167 |

## 36. Pickers and rule builders

New multi-level selectors, visual pickers and boolean rule editors at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 341 | new | `CascadeSelect` | Linked Miller-column dropdowns picking a path through nested option hierarchies. | 35, 74 |
| 342 | new | `TreeSelect` | Collapsible tree inside a dropdown field supporting single or multi-branch checkmarks. | 28, 36 |
| 343 | new | `IconPicker` | Searchable Unicode and Nerd-Font symbol grid with codepoint preview and category tabs. | 30, 51 |
| 344 | new | `EmojiPicker` | Categorized emoji and ASCII-emoticon grid with shortcode filter and recent row. | 12, 51 |
| 345 | new | `ThemePicker` | Live palette switcher previewing every built-in `Theme` swatch on miniature sample rows. | 9, 163 |
| 346 | new | `TimezonePicker` | UTC-offset and IANA zone selector showing live local time and DST delta per entry. | 35, 166 |
| 347 | new | `LocalePicker` | Language, script and region selector with native endonym, direction tag and date preview. | 35, 145 |
| 348 | new | `FontStylePicker` | Terminal text attribute toggle bar (`bold`, `dim`, `italic`, `underline`, `reverse`) with preview. | 39 |
| 349 | new | `MatrixInput` | Small two-dimensional numeric grid editor with tab traversal and row/column totals. | 37, 93 |
| 350 | new | `RuleBuilder` | Nested `AND`/`OR` predicate tree editor with field, comparator and value slots per row. | 28, 92 |

## 37. Matrices and hierarchies

New tabular, hierarchical and multi-column data views at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 351 | new | `ColumnBrowser` | Multi-pane Miller columns browsing deep hierarchies with preview card in the rightmost slot. | 21, 54 |
| 352 | new | `SwimlaneBoard` | Two-axis board crossing horizontal owner or priority lanes with vertical workflow stages. | 95, 99 |
| 353 | new | `CrossTab` | Contingency table showing cell counts, row/column shares and marginal totals bars. | 26, 96 |
| 354 | new | `CardGrid` | Scrollable multi-column gallery of uniform summary cards with keyboard 2D cursor. | 51, 57 |
| 355 | new | `VirtualMatrix` | Callback-backed two-dimensional sheet rendering million-cell grids in constant memory. | 25, 27 |
| 356 | new | `ChecklistTree` | Hierarchical task tree where parent check states roll up tri-state progress from leaves. | 28, 39 |
| 357 | new | `RankOrderList` | Reorderable priority list with grab-and-move keys, rank delta badges and lock pins. | 22 |
| 358 | new | `DualTable` | Synchronized left-and-right tables with shared vertical scroll and row diff markers. | 26, 54 |
| 359 | new | `SummaryTable` | Expandable metric rows pairing a headline rollup with inline sparkline and child breakdown. | 47, 95 |
| 360 | new | `RecordPager` | Single-record vertical field viewer stepping through table rows one form card at a time. | 91, 97 |

## 38. Schedules and time planning

New calendar, shift, timezone and countdown widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 361 | new | `YearCalendar` | Twelve-month compact overview grid coloring busy days, holidays and selected range. | 104, 111 |
| 362 | new | `WeekPlanner` | Seven-day hourly time-block grid with overlapping event slots and current-time rule. | 111, 115 |
| 363 | new | `ShiftGrid` | Roster matrix assigning people across day/evening/night shifts with coverage warnings. | 26, 115 |
| 364 | new | `AvailabilityGrid` | When-to-meet overlap heatmap aggregating participant free/busy blocks across days. | 104, 114 |
| 365 | new | `WorldClockGrid` | Multi-city time comparison strip highlighting overlapping business hours across zones. | 116, 166 |
| 366 | new | `CountdownTile` | Large block-digit countdown timer with target label, progress bar and overdue state. | 45, 62, 166 |
| 367 | new | `PomodoroTimer` | Focus/break cycle timer with session dots, pause/skip controls and completed-cycle counter. | 45, 166 |
| 368 | new | `MilestoneTrack` | Horizontal release timeline plotting dated diamond milestones, slip deltas and today line. | 100, 123 |
| 369 | new | `RecurrencePicker` | Repeat-rule control (`daily`, `weekly`, weekday mask, `until`/count) with next-dates preview. | 39, 111 |
| 370 | new | `TimelineScrubber` | Playhead transport bar with zoomable time ruler, in/out range handles and bookmark ticks. | 38, 166 |

## 39. Prose and publishing

New document reading, authoring, presentation and reference widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 371 | new | `FootnotePane` | Linked bottom reference tray displaying numbered footnotes or endnotes for the visible page. | 63, 70 |
| 372 | new | `TocSidebar` | Scroll-synced table of contents with reading-progress percentages per chapter. | 28, 70 |
| 373 | new | `GlossaryList` | Alphabetically indexed definition list with letter jump bar and cross-reference links. | 22, 61 |
| 374 | new | `FrontmatterCard` | Document metadata header rendering YAML/TOML title, authors, tags, date and status badge. | 57, 71 |
| 375 | new | `ManpageView` | Unix manual viewer with section jump keys, bold/underline overstrike decoding and flag search. | 43, 70 |
| 376 | new | `EpubReader` | Chaptered two-column or single-column book reader with progress footer and margin bookmarks. | 63, 70 |
| 377 | new | `SlideDeck` | Terminal presentation viewer with slide transitions, speaker notes split and timer bar. | 62, 63 |
| 378 | new | `TableEditor` | Markdown and ASCII pipe-table editor with column alignment toggles and auto-padding. | 93, 169 |
| 379 | new | `AsciiDiagram` | Box-and-arrow Unicode diagram canvas with keyboard box drawing and connector routing. | 41, 49 |
| 380 | new | `CitationCard` | Formatted bibliographic entry card (`BibTeX`/DOI) with copy-cite key and abstract fold. | 55, 57 |

## 40. Serialization and wire formats

New structured binary, schema and payload inspection widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 381 | new | `ProtobufView` | Wire-tag and decoded message tree pairing field numbers, wire types and byte lengths. | 28, 68 |
| 382 | new | `MsgpackView` | Collapsible MessagePack value tree with tag-byte hex prefix and scalar type coloring. | 67, 68 |
| 383 | new | `CborView` | CBOR major-type and semantic-tag inspector with indefinite-length chunk breakdown. | 67, 68 |
| 384 | new | `Asn1View` | DER/BER TLV tree showing tag class, OID names, length bytes and linked hex slice. | 28, 68 |
| 385 | new | `BsonView` | Document viewer for BSON records displaying ObjectId timestamps, subtypes and sizes. | 67 |
| 386 | new | `ParquetSchema` | Columnar schema tree showing repetition/definition levels, physical types and encodings. | 94, 206 |
| 387 | new | `AvroSchema` | Record, union and enum schema explorer with evolution compatibility badges. | 94, 206 |
| 388 | new | `GraphqlView` | Query and schema type explorer linking fields, arguments, directives and deprecation notes. | 28, 65 |
| 389 | new | `JwtBuilder` | Interactive header and claims table previewing encoded Base64URL segments and byte length. | 97, 282 |
| 390 | new | `Base64Inspector` | Side-by-side encoded text and decoded UTF-8/hex preview for Base64, Base32 and hex blobs. | 54, 68 |

## 41. Status and telemetry strips

New compact operational headers, feeds and readiness indicators at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 391 | new | `HealthBanner` | Overall system state bar rolling up subsystem counts (`healthy`, `degraded`, `down`) with drill key. | 71, 194 |
| 392 | new | `CountdownBanner` | Timed maintenance or session-expiry strip with live remaining duration and extend button. | 166, 194 |
| 393 | new | `QuotaTile` | Compact resource card showing used/limit numbers, threshold gauge and reset countdown. | 45, 80 |
| 394 | new | `ActivityFeed` | Chronological actor-verb-object stream with relative timestamps, avatars and filter pills. | 100, 197 |
| 395 | new | `ChangelogFeed` | Versioned what's-new stream grouping `added`, `changed` and `fixed` badges by release date. | 63, 71 |
| 396 | new | `StageIndicator` | Compact pipeline pill strip showing current environment or lifecycle phase at a glance. | 71, 77 |
| 397 | new | `SlaIndicator` | Response/resolution timer badge coloring remaining SLA margin and breach overtime. | 71, 166 |
| 398 | new | `HeartbeatStrip` | Rolling tick-by-tick liveness squares showing recent probes, missed beats and latency shade. | 47, 121 |
| 399 | new | `ReadinessChecklist` | Pre-flight gate panel blocking a primary submit button until required checks turn green. | 39, 40 |
| 400 | new | `SystemTray` | Compact right-aligned status icons and counters bar with per-indicator detail popovers. | 60, 74 |

## 42. Archives and file workflows

New file comparison, archive, checksum and batch-renaming widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 401 | new | `ArchiveBrowser` | Tar/zip virtual tree showing compressed vs uncompressed sizes, ratios and extract request. | 94, 118 |
| 402 | new | `FolderDiff` | Side-by-side directory tree comparison marking left-only, right-only and modified files. | 66, 118 |
| 403 | new | `SyncQueue` | File transfer queue with per-item byte progress, transfer speed, retries and pause/cancel. | 76, 118 |
| 404 | new | `DiskTree` | Hierarchical directory size breakdown bars (`ncdu`-style) with drill-in navigation. | 45, 94 |
| 405 | new | `TrashBin` | Deleted items table with original path, deletion age, size and restore or purge actions. | 26, 118 |
| 406 | new | `ChecksumCard` | Hash verification card comparing expected vs computed SHA-256/BLAKE3 digests byte-by-byte. | 57, 71 |
| 407 | new | `MountPicker` | Removable volume and network share selector with free-space bars and eject key. | 35, 45 |
| 408 | new | `RecentFiles` | Pinned and recent file launcher showing parent folder, last-opened age and missing-file flag. | 22, 118 |
| 409 | new | `BookmarkFolders` | Quick-access directory sidebar grouping project roots, cloud mounts and XDG folders. | 22, 118 |
| 410 | new | `BatchRenamer` | Pattern-and-preview table showing before/after filenames, numbering tokens and collision alerts. | 26, 66 |

## 43. Pixel, audio and media

New creative, audio-engineering and timeline media widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 411 | new | `PixelCanvas` | Editable half-block and quadrant pixel grid with cursor brush, eyedropper and mirror mode. | 119, 165 |
| 412 | new | `SpriteSheet` | Tile atlas selector with frame index, onion-skin preview and animation loop playback. | 119, 168 |
| 413 | new | `PaletteEditor` | Indexed 16/256-color swatch grid with slot swap, gradient ramp fill and contrast readout. | 87, 144 |
| 414 | new | `SpectrumAnalyzer` | Real-time frequency-band vertical bars with peak-hold caps and logarithmic Hz axis. | 48, 165 |
| 415 | new | `VuMeter` | Stereo L/R dBFS bar meters with RMS fill, peak-hold tick and clip latch indicator. | 45 |
| 416 | new | `EqualizerBands` | Multi-band parametric/graphic gain sliders (`-12..+12 dB`) with Q readout and bypass toggle. | 38 |
| 417 | new | `MidiMonitor` | Scrolling MIDI event table decoding channel, note name, velocity bar and CC values. | 26, 45 |
| 418 | new | `DrumGrid` | Sixteen-step rhythm sequencer matrix with accent levels, playhead column and mute keys. | 51, 304 |
| 419 | new | `SubtitleTrack` | Timecoded caption list with CPS reading-speed warnings, overlap alerts and active cue highlight. | 26, 166 |
| 420 | new | `TimecodeBar` | `HH:MM:SS:FF` transport readout with frame-rate badge, loop markers and jog shuttle keys. | 62, 166 |

## 44. Knowledge, notes and tasks

New personal-knowledge, study, journaling and decision-making widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 421 | new | `BacklinkList` | Incoming and outgoing wiki-link panel with surrounding sentence context snippets. | 22, 63 |
| 422 | new | `TagCloud` | Frequency-weighted tag grid scaling emphasis and count badges for quick topic filtering. | 52, 196 |
| 423 | new | `HabitGrid` | Multi-habit streak matrix showing daily completion cells, current streak and consistency rate. | 104, 111 |
| 424 | new | `DailyJournal` | Date-indexed log view pairing a mini calendar jumper with bullet entries and mood/tag pills. | 63, 111 |
| 425 | new | `FlashcardDeck` | Spaced-repetition prompt/reveal card with `Again`/`Hard`/`Good`/`Easy` interval buttons. | 40, 57 |
| 426 | new | `ReadingQueue` | Saved articles and papers list with estimated read minutes, progress bar and archive action. | 22, 45 |
| 427 | new | `InboxZero` | Rapid triage card deck with single-key `keep`, `defer`, `delegate` and `archive` actions. | 57, 198 |
| 428 | new | `DecisionMatrix` | Weighted criteria scoring table computing ranked option totals live as weights change. | 26, 37 |
| 429 | new | `GoalTracker` | Objective and key-result tree rolling up weighted child progress bars and confidence status. | 45, 94 |
| 430 | new | `Scratchpad` | Persistent quick-note drawer with numbered slots, timestamped clips and clear confirmation. | 33, 59 |

## 45. Messaging and presence

New team chat, email, forum and collaboration widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 431 | new | `ThreadSidebar` | Nested reply thread pane anchored to a parent message with participant count and follow toggle. | 139, 177 |
| 432 | new | `ChannelList` | Grouped rooms and direct-message sidebar with unread badges, mute icons and mention alerts. | 22, 71 |
| 433 | new | `ReactionBar` | Pill strip of emoji/symbol reaction counts under a message with toggle-mine and add button. | 52, 196 |
| 434 | new | `TypingStrip` | Compact status line formatting active typers, slow-mode cooldown and connection state. | 46, 60 |
| 435 | new | `PollCard` | Multi-option vote card with percentage bars, voter count, deadline and single/multi-choice keys. | 39, 45 |
| 436 | new | `MailInbox` | Threaded email message table with unread dot, attachment glyph, sender, subject and labels. | 26, 71 |
| 437 | new | `MailHeaderCard` | Collapsible RFC-5322 envelope card (`From`, `To`, `Cc`, `DKIM`/`SPF`/`DMARC` verification). | 55, 71 |
| 438 | new | `ContactCard` | Person profile card displaying monogram tile, role, timezone local clock and communication links. | 57, 197 |
| 439 | new | `PresenceList` | Team roster grouped by `online`, `busy`, `away` and `offline` status with custom status text. | 22, 197 |
| 440 | new | `ReadReceipts` | Compact delivery, seen-by avatar cluster and timestamp trail for outbound messages. | 166, 197 |

## 46. Accessibility and localization

New inspection, internationalization and UI debugging widgets at the root of `zui`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 441 | new | `ContrastChecker` | Foreground/background WCAG contrast ratio calculator with AA/AAA pass badges and fix slider. | 87, 144 |
| 442 | new | `KeycastOverlay` | Corner HUD echoing recent key chords and mouse clicks for demos, screencasts and tutorials. | 8, 73 |
| 443 | new | `InputEcho` | Raw terminal event inspector decoding `Key`, modifiers, kitty flags, paste chunks and mouse coords. | 18, 69 |
| 444 | new | `FocusRingView` | Diagnostic overlay outlining focus order numbers, layer depth and active `Focus` target rects. | 20 |
| 445 | new | `TranslationTable` | Side-by-side source and target locale string grid flagging missing keys and format-arg mismatches. | 26, 93 |
| 446 | new | `PluralRuleCard` | CLDR plural-category preview (`zero`, `one`, `two`, `few`, `many`, `other`) with sample counts. | 57, 97 |
| 447 | new | `GlyphInspector` | Single-cluster zoom card showing UTF-8 bytes, codepoints, display width and bidi class. | 12, 145 |
| 448 | new | `UnicodeBlockBrowser` | Paged Unicode codepoint chart by block with hex offsets, glyph cells and search filter. | 11, 51 |
| 449 | new | `ColorBlindPreview` | Palette diagnostic matrix simulating deuteranopia, protanopia, tritanopia and 16-color reduction. | 19, 144 |
| 450 | new | `LayoutRuler` | Column and row cell coordinate rulers with crosshair readout for measuring widget geometry. | 7, 20 |

## 47. Distribution and inference plots

New statistical and model-calibration plots in `zui.charts`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 451 | new | `QqPlot` | Quantile-quantile scatter against a reference line to inspect tail skew and normality. | 49, 102 |
| 452 | new | `EcdfPlot` | Empirical cumulative distribution step curves comparing sample percentiles across groups. | 49 |
| 453 | new | `BeeswarmPlot` | Non-overlapping jittered strip of individual observations around group medians. | 102, 105 |
| 454 | new | `RaincloudPlot` | Half-density ridge paired with box quartiles and raw sample dots per category. | 105, 211 |
| 455 | new | `ErrorBarChart` | Point estimates with asymmetric confidence intervals or standard-deviation whiskers. | 48, 49 |
| 456 | new | `ConfidenceBand` | Trend line enclosed by shaded `50%` and `95%` prediction interval bands. | 101, 165 |
| 457 | new | `KernelDensity` | Smoothed continuous density curves overlaid for one or more numeric distributions. | 49, 101 |
| 458 | new | `StemLeafPlot` | Classic stem-and-leaf tabular distribution preserving exact significant digits. | 26 |
| 459 | new | `ResidualPlot` | Fitted-value vs residual scatter with zero baseline and leverage outlier markers. | 49, 102 |
| 460 | new | `CalibrationCurve` | Predicted probability bins vs observed frequency against the ideal diagonal with Brier readout. | 49, 220 |

## 48. Relational and flow charts

New multi-stage flow, radial and structural plots in `zui.charts`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 461 | new | `AlluvialChart` | Multi-stage categorical flow ribbons tracking cohort transitions across three or more steps. | 165, 215 |
| 462 | new | `ArcDiagram` | Linear node axis with semicircular above/below arcs weighted by link strength. | 49, 126 |
| 463 | new | `AdjacencyMatrix` | Seriated node-by-node connectivity grid shaded by edge weight and direction. | 104, 126 |
| 464 | new | `Dendrogram` | Hierarchical clustering merge tree scaled by linkage distance with cut-threshold line. | 28, 49 |
| 465 | new | `VoronoiMap` | Nearest-seed cell tessellation over a 2D plane shaded by region metric. | 49, 165 |
| 466 | new | `TernaryPlot` | Three-component barycentric triangle plot for compositional ratios summing to `100%`. | 49, 102 |
| 467 | new | `PolarChart` | Angle-by-radius series plot on concentric rings and degree spokes. | 49, 108 |
| 468 | new | `RoseChart` | Nightingale coxcomb/wind-rose wedges whose radius encodes directional frequency. | 107, 108 |
| 469 | new | `StreamGraph` | Center-baseline stacked organic flow layers showing category volume over time. | 101, 165 |
| 470 | new | `SpiderComparison` | Multi-entity overlaid radar polygons with delta table for the selected spoke. | 108, 181 |

## 49. Signal and scientific plots

New electrical, RF, dynamical-systems and DSP plots in `zui.charts`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 471 | new | `BodePlot` | Dual stacked log-frequency plots of magnitude (`dB`) and phase (`deg`) with gain/phase margins. | 49, 181 |
| 472 | new | `NyquistPlot` | Complex-plane parametric transfer locus with `(-1, 0)` critical stability marker. | 49, 102 |
| 473 | new | `SmithChart` | Normalized impedance reflection grid plotting RF load trajectories and VSWR circle. | 49 |
| 474 | new | `Spectrogram` | Scrolling time-by-frequency intensity waterfall using sub-cell heat shading. | 104, 165 |
| 475 | new | `PhasorDiagram` | Rotating complex vector arrows showing amplitude and phase angle offsets from reference. | 49 |
| 476 | new | `PhasePortrait` | State-space trajectory (`x` vs `dx/dt`) with nullclines and equilibrium markers. | 49, 213 |
| 477 | new | `AutocorrelationPlot` | Lag stem correlogram (`ACF`/`PACF`) with significance threshold bands. | 48, 49 |
| 478 | new | `PowerSpectrum` | Periodogram / PSD curve (`dB/Hz`) with annotated harmonic peak cursors. | 49, 181 |
| 479 | new | `EyeDiagram` | Overlaid high-speed symbol transitions revealing timing jitter and noise margin opening. | 49, 165 |
| 480 | new | `ConstellationPlot` | Digital modulation I/Q scatter (`QPSK`, `16-QAM`) with decision grid and EVM readout. | 49, 102 |

## 50. Product and delivery analytics

New agile, funnel, experiment and KPI charts in `zui.charts`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 481 | new | `BurnupChart` | Completed work and total scope lines converging toward a milestone forecast date. | 49, 101 |
| 482 | new | `BurndownChart` | Remaining effort curve against ideal glidepath with scope-change annotations. | 49, 181 |
| 483 | new | `CumulativeFlow` | Stacked workflow-stage bands revealing WIP growth and bottleneck queue time. | 101, 181 |
| 484 | new | `VelocityChart` | Iteration planned vs completed bars with rolling three-sprint average line. | 48, 49 |
| 485 | new | `LeadTimeChart` | Cycle-time scatter and percentile bands (`p50`, `p85`, `p95`) across delivered items. | 102, 456 |
| 486 | new | `RetentionCurve` | Day-N survival curves comparing onboarding cohorts over elapsed periods. | 49, 181 |
| 487 | new | `AbTestCard` | Control vs variant lift interval chart with sample sizes, p-value and winner badge. | 57, 455 |
| 488 | new | `GoalFunnel` | Stepwise conversion bars showing drop-off rates and segment comparison deltas. | 48, 165 |
| 489 | new | `KpiScorecard` | Multi-metric executive table pairing actual, target, bullet bar and trailing sparkline. | 26, 47 |
| 490 | new | `VarianceBridge` | Plan-to-actual decomposition bars highlighting positive and negative driver deltas. | 48, 181 |

## 51. Market microstructure

New price-action, fixed-income and derivatives plots in `zui.charts`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 491 | new | `DepthChart` | Mirrored cumulative bid and ask step walls meeting at the mid-market spread price. | 101, 301 |
| 492 | new | `VolumeProfile` | Horizontal price-level volume histogram (`VPVR`) marking point of control and value area. | 48, 106 |
| 493 | new | `RenkoChart` | Time-independent fixed-size price bricks filtering noise into clean trend reversals. | 106 |
| 494 | new | `HeikinAshiChart` | Smoothed averaged-bar candlesticks highlighting sustained momentum and reversal wicks. | 106 |
| 495 | new | `PointFigureChart` | Classic `X` and `O` reversal columns condensing multi-week support and resistance breakouts. | 49 |
| 496 | new | `YieldCurve` | Maturity-by-rate term structure comparing current, prior-month and year-ago curves. | 49, 181 |
| 497 | new | `OptionChain` | Strike-centered straddle table pairing call and put bid/ask, IV, volume and open interest. | 26, 301 |
| 498 | new | `PayoffDiagram` | Multi-leg options P&L curve at expiry and T+0 with breakeven and max-loss markers. | 49, 181 |
| 499 | new | `CorrelationGrid` | Lower-triangular asset correlation matrix colored from `-1.0` inverse to `+1.0` lockstep. | 104 |
| 500 | new | `DrawdownChart` | Underwater peak-to-trough percentage curve marking deepest drawdown and recovery duration. | 101, 181 |

## 52. Portfolio and risk analytics

New position, execution, risk-factor and treasury views in `zui.charts`.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 501 | new | `PortfolioWeights` | Target vs actual allocation bars with drift percentages and rebalance trade hints. | 45, 48 |
| 502 | new | `PositionTable` | Open holdings grid showing quantity, average cost, mark price, unrealized P&L and day change. | 26, 302 |
| 503 | new | `TradeTape` | Time-and-sales execution stream coloring aggressor side, print size and block-trade flags. | 26, 301 |
| 504 | new | `GreeksMatrix` | Portfolio exposure grid aggregating `Delta`, `Gamma`, `Vega` and `Theta` by underlying and expiry. | 26, 96 |
| 505 | new | `RiskHeatmap` | Spot-shock vs volatility-shock scenario P&L grid for stress-testing positions. | 96, 104 |
| 506 | new | `SharpeTile` | Risk-adjusted return summary card (`Sharpe`, `Sortino`, `Calmar`, annualized vol and equity spark). | 47, 80 |
| 507 | new | `TaxLotList` | Per-acquisition lot breakdown showing holding period, short/long-term status and harvestable loss. | 26, 111 |
| 508 | new | `CashflowLadder` | Dated inflows, outflows and cumulative liquidity balance bars with minimum-reserve line. | 48, 111 |
| 509 | new | `FxCrossMatrix` | Currency-pair cross-rate grid (`USD`, `EUR`, `JPY`, `GBP`, `CHF`) with pip change coloring. | 26, 104 |
| 510 | new | `CandleScanner` | Multi-timeframe signal grid (`1m`, `15m`, `1h`, `4h`, `1D`) across watched symbols. | 26, 121 |

## 53. Prompt and context engineering

New widgets in `zui.ai` for context budgeting, token probabilities and prompt libraries.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 511 | new | `SystemPromptCard` | Collapsible system-instruction card with role tags, token count, hash and quick-lock toggle. | 55, 160 |
| 512 | new | `ContextWindowMap` | Proportional block map of the context window (`system`, `memory`, `RAG`, `history`, `headroom`). | 45, 165 |
| 513 | new | `CacheHitMeter` | Prompt-cache prefix reuse bar comparing cached, newly written and uncached input tokens. | 45, 157 |
| 514 | new | `LogprobView` | Token-by-token confidence highlight view with top-K alternative token popover at the cursor. | 13, 74 |
| 515 | new | `TokenStreamView` | Live token-chunk inspector revealing token boundaries, IDs, byte escapes and tok/s cadence. | 69, 157 |
| 516 | new | `StopReasonBadge` | Turn termination pill (`end_turn`, `max_tokens`, `tool_use`, `stop_sequence`, `refusal`) with detail. | 71 |
| 517 | new | `TemperatureDial` | Compact sampling parameter strip (`temperature`, `top_p`, `top_k`, `max_tokens`, `seed`). | 37, 38 |
| 518 | new | `VariableBindings` | Live template-slot inspector showing bound values, truncation warnings and missing-slot errors. | 97, 160 |
| 519 | new | `PromptLibrary` | Categorized saved-prompt browser with version tags, variable chips and insert request. | 22, 196 |
| 520 | new | `PersonaPicker` | Agent profile selector showing model preset, toolset summary, tone description and avatar. | 35, 197 |

## 54. Multi-agent orchestration

New widgets in `zui.ai` for agent graphs, shared state, MCP resources and human-in-the-loop queues.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 521 | new | `WorkflowDag` | Directed agent-step graph coloring completed, active, branched and retried nodes. | 126, 221 |
| 522 | new | `BlackboardView` | Shared multi-agent key-value workspace highlighting recent writer agent and revision count. | 97, 221 |
| 523 | new | `ConsensusVote` | Ensemble/debate comparison card tallying candidate answers, judge scores and quorum state. | 57, 221 |
| 524 | new | `ToolRetryCard` | Failed-tool recovery card showing error trace, backoff timer, mutated args and manual retry key. | 158 |
| 525 | new | `McpResourceTree` | Connected MCP server URI tree browsing exposed files, database schemas and live subscriptions. | 28, 158 |
| 526 | new | `McpPromptList` | Server-advertised MCP prompt templates with required argument inputs and preview. | 22, 160 |
| 527 | new | `WebhookToolCard` | Outbound HTTP tool-call card displaying method, URL, status badge, latency and redacted headers. | 57, 158 |
| 528 | new | `BrowserStepCard` | Headless web-agent action card showing navigated URL, DOM selector, action kind and text excerpt. | 57, 158 |
| 529 | new | `CodeExecCard` | Sandboxed interpreter cell showing language, stdin, stdout/stderr tail, exit code and runtime. | 65, 158 |
| 530 | new | `HumanQueue` | Escalated agent questions inbox prioritized by blocking age, risk level and quick-reply choices. | 26, 159 |

## 55. Retrieval and knowledge graphs

New widgets in `zui.ai` for vector collections, chunking, hybrid reranking and corpus ingestion.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 531 | new | `IndexStatusCard` | Embedding index summary showing document count, dimensions, HNSW build progress and staleness. | 45, 57 |
| 532 | new | `ChunkSplitter` | Live document preview marking chunk boundaries, token lengths and overlap regions as settings change. | 63, 157 |
| 533 | new | `HybridRanker` | Side-by-side BM25 lexical vs dense vector rank fusion breakdown (`RRF` weights and final score). | 26, 45 |
| 534 | new | `RerankComparison` | Before-and-after cross-encoder reranking list with rank movement arrows and relevance bars. | 22, 45 |
| 535 | new | `VectorCollectionList` | Namespace/collection table showing vector count, metric (`cosine`/`dot`/`L2`), quantization and RAM. | 26 |
| 536 | new | `KnowledgeTriples` | Extracted `(subject, predicate, object)` graph facts table with confidence and source jump. | 26, 61 |
| 537 | new | `CitationGraph` | Grounding network linking answer claims on the left to retrieved source passages on the right. | 54, 126 |
| 538 | new | `QueryRewriteCard` | Multi-query expansion card showing user question, decomposed sub-queries and hit counts. | 57, 158 |
| 539 | new | `DocIngestionQueue` | Corpus indexing pipeline table tracking parse, chunk, embed and upsert stages per document. | 26, 76 |
| 540 | new | `DriftAlertCard` | Embedding and topic distribution shift monitor flagging unindexed query clusters. | 47, 72 |

## 56. Evaluation and red-teaming

New widgets in `zui.ai` for LLM judges, arena comparisons, regressions and safety audits.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 541 | new | `JudgeRubricCard` | LLM-as-judge criterion breakdown showing per-axis scores, chain-of-thought critique and pass bar. | 45, 57 |
| 542 | new | `PairwiseArena` | Blind A/B model response duel pane with `Left`/`Tie`/`Right` vote keys and Elo reveal. | 40, 54 |
| 543 | new | `RegressionDiff` | Eval-run comparison table surfacing newly failing cases, score improvements and latency shifts. | 26, 66 |
| 544 | new | `HallucinationList` | Claim-by-claim faithfulness audit flagging unsupported spans against retrieved evidence. | 22, 72 |
| 545 | new | `PiiRedactionView` | Text inspector highlighting detected emails, keys, SSNs and names with mask/unmask toggle. | 13, 71 |
| 546 | new | `JailbreakMonitor` | Adversarial probe log classifying injection category, classifier score and blocked/allowed outcome. | 26, 71 |
| 547 | new | `PolicyRuleList` | Input/output guardrail rules table with trigger counts, severity action and enable switches. | 26, 39 |
| 548 | new | `ToxicityMeter` | Multi-category content-moderation bars (`hate`, `self-harm`, `pii`, `malware`) with threshold line. | 45 |
| 549 | new | `LatencyHistogram` | TTFT and end-to-end turn latency distribution comparing `p50`, `p95` and `p99` across models. | 103 |
| 550 | new | `GoldenSetBrowser` | Curated benchmark test-case manager with tag filters, expected-tool assertions and edit request. | 26, 98 |

## 57. Model serving and fine-tuning

New widgets in `zui.ai` for training runs, LoRA adapters, KV caches and inference routing.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 551 | new | `LossCurve` | Dual training and validation loss plot with learning-rate schedule strip and best-checkpoint pin. | 49, 181 |
| 552 | new | `LoraAdapterList` | Hot-swappable LoRA adapters table showing base model, rank `r`, alpha, VRAM size and active toggle. | 26, 39 |
| 553 | new | `QuantizationTable` | Precision comparison grid (`FP16`, `BF16`, `Q8_0`, `Q4_K_M`) trading off VRAM, tok/s and perplexity. | 26 |
| 554 | new | `KvCacheMeter` | Paged-attention KV block utilization bar showing active sequences, preempted requests and hit rate. | 45 |
| 555 | new | `BatchThroughput` | Continuous-batching monitor plotting concurrent in-flight sequences against aggregate tok/s. | 47, 80 |
| 556 | new | `ModelRouterCard` | Intent-based routing table showing classifier rule, chosen tier model, win rate and cost saved. | 26, 57 |
| 557 | new | `FallbackChain` | Ordered provider failover pipeline (`primary -> backup -> local`) with circuit state and latency. | 77, 121 |
| 558 | new | `CheckpointBrowser` | Training step checkpoints table with eval metric delta, disk footprint and promote/prune keys. | 26 |
| 559 | new | `InferenceQueue` | Pending generation requests table sorted by priority tier, prompt length and queue wait time. | 26 |
| 560 | new | `ProviderHealth` | Multi-provider API status matrix (`OpenAI`, `Anthropic`, `Local`, `Bedrock`) with error rate and RPM. | 26, 121 |

## 58. Editor chrome and navigation

New widgets in `zui.code` for modal editing indicators, gutters, folds, bookmarks and multi-cursor navigation.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 561 | new | `ModeLine` | Modal editor status strip showing mode badge (`NORMAL`, `INSERT`, `VISUAL`), pending operator, register and macro recording dot. | 60, 71 |
| 562 | new | `RegisterList` | Yank and macro register table previewing register key, content kind (`char`/`line`/`block`), byte size and first line. | 26, 65 |
| 563 | new | `MarkList` | Local and global file marks table (`a-z`, `A-Z`, `0-9`) with line preview and jump or delete keys. | 26, 65 |
| 564 | new | `JumpStack` | Backward and forward cursor-jump history list marking current position, file path and target snippet. | 22, 65 |
| 565 | new | `UndoTree` | Branching edit-history tree with timestamps, saved-state markers and diff preview for the selected revision. | 28, 66 |
| 566 | new | `MultiCursorBar` | Compact HUD counting active cursors, selection byte spans, alignment mode and collapse-to-primary shortcut. | 60, 71 |
| 567 | new | `FoldMap` | Hierarchical fold-region sidebar listing folded blocks, line counts and expand/collapse-level actions. | 28, 65 |
| 568 | new | `IndentGuides` | Scope-indentation overlay previewing tab/space width, mixed-indent warnings and active block guide column. | 65 |
| 569 | new | `HoverCard` | Floating symbol documentation and type-signature popover with scrollable Markdown body and go-to-type key. | 63, 74 |
| 570 | new | `CodeLensBar` | Inline actionable annotations (`3 references`, `Run test`, `Debug`, `2 implementations`) above declarations. | 50, 65 |

## 59. Refactoring and static metrics

New widgets in `zui.code` for structural search, complexity analysis, clones and dead-code cleanup.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 571 | new | `ExtractPreview` | Refactoring preview splitting extracted function parameters, return values and call-site replacement diff. | 54, 66 |
| 572 | new | `StructuralSearch` | AST pattern query and rewrite pane matching metavariables (`$EXPR`, `$ARGS`) across source files. | 65, 95 |
| 573 | new | `ComplexityTable` | Functions ranked by cyclomatic and cognitive complexity, nesting depth, line count and risk badge. | 26, 71 |
| 574 | new | `CloneDetector` | Duplicate code-block pairs pairing token similarity score, line spans and side-by-side snippet diff. | 54, 66 |
| 575 | new | `DeadCodeList` | Unreferenced symbols, unused imports and unreachable branches grouped by module with safe-prune checkboxes. | 36, 95 |
| 576 | new | `ImportOrganizer` | Grouped import sorter previewing stdlib, external and local sections plus unused-import removals. | 65, 66 |
| 577 | new | `ApiDiffView` | Public symbol surface comparison flagging breaking signature edits, removed exports and new additions. | 66, 71 |
| 578 | new | `TraitMatrix` | Types-by-interfaces capability matrix marking implemented, blanket-derived and missing methods. | 26, 104 |
| 579 | new | `CouplingMatrix` | Afferent/efferent package coupling and instability grid highlighting entangled module pairs. | 104, 239 |
| 580 | new | `CodeMetricsCard` | Language breakdown card tallying code, comment and blank lines alongside file count and churn sparkline. | 47, 57 |

## 60. Linting, docs and notebooks

New widgets in `zui.code` for formatter previews, doc coverage, interactive cells and language-server health.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 581 | new | `LintRuleBrowser` | Searchable linter rules catalog showing rule ID, category, severity selector and pass/fail example. | 26, 65 |
| 582 | new | `FormatDiffCard` | Style-rule preview comparing unformatted and formatted code as width, indent or wrap options toggle. | 54, 66 |
| 583 | new | `DocCoverageTable` | Module-by-module public doc-comment coverage bars counting documented, missing and broken-example items. | 26, 45 |
| 584 | new | `DoctestRunner` | Embedded documentation example runner listing extracted fenced blocks, stdout diff and pass/fail state. | 26, 65 |
| 585 | new | `NotebookCell` | Executable literate-code cell pairing source block, execution counter, elapsed pill and rich text/table output. | 57, 65 |
| 586 | new | `NotebookOutline` | Section and cell navigator showing execution order, dirty-output flags, kernel status and run-below key. | 28, 71 |
| 587 | new | `ReplHistory` | Interactive evaluation history pairing numbered input expressions with pretty-printed return values and types. | 22, 65 |
| 588 | new | `SpellcheckList` | Identifier-aware prose and comment typo list splitting camelCase tokens with dictionary/ignore actions. | 26, 65 |
| 589 | new | `SemanticTokensView` | Cursor token inspector listing LSP token type, modifier bitmask, TextMate scope and resolved `Style`. | 65, 97 |
| 590 | new | `LspStatusPanel` | Language-server dashboard tracking indexing progress, capabilities, request latency and restart action. | 45, 57 |

## 61. Packages and monorepos

New widgets in `zui.code` for dependency trees, lockfiles, licenses, workspace targets and cross-language FFI.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 591 | new | `DependencyTree` | Transitive package dependency tree flagging duplicate versions, optional features and overridden paths. | 28, 71 |
| 592 | new | `LockfileDiff` | Dependency upgrade table classifying bumped, downgraded, added and removed packages with semver risk tags. | 26, 71 |
| 593 | new | `LicenseMatrix` | Dependency license inventory (`MIT`, `Apache-2.0`, `MPL-2.0`, `GPL`) checking compatibility against policy. | 26, 71 |
| 594 | new | `WorkspacePackages` | Monorepo member packages table showing local path, version, private flag and reverse-dependent count. | 26 |
| 595 | new | `FeatureFlagMatrix` | Build-time package feature toggles and implied sub-features mapped against enabled target profiles. | 26, 39 |
| 596 | new | `ToolchainPicker` | Installed compiler and SDK versions list (`0.16.0`, `nightly`, cross targets) with active pin and checksum. | 22, 71 |
| 597 | new | `CrossTargetGrid` | OS-by-CPU compilation matrix (`linux`/`macos`/`windows` × `x86_64`/`aarch64`/`wasm32`) with build status cells. | 26, 121 |
| 598 | new | `FfiBindingsView` | C header-to-host binding inspector pairing extern declarations, ABI calling conventions and size checks. | 54, 65 |
| 599 | new | `VendorAuditList` | Vendored third-party directories table tracking upstream URL, pinned commit, local patch count and drift. | 26 |
| 600 | new | `AffectedTargets` | Changed-files impact tree highlighting affected monorepo libraries, binaries and test suites to rebuild. | 28, 239 |

## 62. History and conflict workflows

New widgets in `zui.git` for three-way conflicts, patch series, range-diffs, rerere caches and sparse checkouts.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 601 | new | `ConflictQueue` | Unmerged paths list showing conflict kind (`both modified`, `deleted by us`), hunk progress and resolution state. | 26, 128 |
| 602 | new | `HunkNavigator` | Focused hunk-by-hunk patch stepper with context radius adjustment, stage/discard/split keys and progress pill. | 66, 77 |
| 603 | new | `FileHistoryList` | Single-file revision timeline across renames showing commit, author, line delta bar and inline diff preview. | 26, 66 |
| 604 | new | `LineLogView` | `git log -L` evolution viewer tracing how a selected function or line range changed commit by commit. | 65, 66 |
| 605 | new | `RangeDiffView` | Rebased series comparison matching old and new commits and coloring meta-diffs inside modified patches. | 66, 127 |
| 606 | new | `PatchSeries` | Numbered `format-patch` / mailing-list stack (`[PATCH 0/N]`..`N/N`) with cover-letter status and version tag. | 22, 71 |
| 607 | new | `StackGraph` | Stacked-branches dependency ladder showing parent-child PR chain, needs-restack flags and sync order. | 127, 241 |
| 608 | new | `RerereList` | Recorded conflict-resolution cache listing fingerprint, matched path, recorded age and forget/apply keys. | 26, 128 |
| 609 | new | `LfsObjects` | Git LFS tracked-blobs table displaying pointer OID, hydrated state, lock owner and local cache size. | 26, 71 |
| 610 | new | `SparseCheckoutTree` | Repository directory tree with cone-mode inclusion toggles and on-disk working-tree size estimate. | 28, 39 |

## 63. Code review and forge triage

New widgets in `zui.git` for review matrices, merge queues, commit-lint checks, labels and repository insights.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 611 | new | `ReviewerMatrix` | Reviewers-by-team approval grid tracking requested, commented, changes-requested and approved states. | 26, 197 |
| 612 | new | `SuggestionCard` | Inline proposed-edit review comment rendering applyable line diff, author note and batch-commit checkbox. | 39, 66 |
| 613 | new | `FileViewedTree` | PR changed-files tree with `viewed` checkboxes, since-last-review dirty badges and diff-line bars. | 39, 94 |
| 614 | new | `MergeQueueView` | Speculative CI merge train displaying queued PR batches, predicted wait time and bisect-on-failure slot. | 26, 77 |
| 615 | new | `BranchProtectionCard` | Target-branch policy checklist (`2 approvals`, `signed commits`, `linear history`, `passing checks`). | 39, 57 |
| 616 | new | `CommitLintCard` | Conventional-commit validator checking subject length, type/scope enum, breaking `!` and required trailers. | 57, 71 |
| 617 | new | `TrailerEditor` | Structured commit-footer editor (`Co-authored-by`, `Fixes`, `Signed-off-by`, `Reviewed-by`) with contact completion. | 81, 93 |
| 618 | new | `LabelPicker` | Multi-select forge label popup with color swatches, descriptions and create-label inline row. | 36, 196 |
| 619 | new | `MilestoneCard` | Forge milestone summary showing due date, open/closed issue counts, completion bar and burndown delta. | 45, 57 |
| 620 | new | `ContributorGrid` | Author commit-activity heatmap and ownership share table across directories over a sliding window. | 26, 104 |

## 64. Releases and provenance

New widgets in `zui.git` for release assets, cryptographic attestations, SBOMs, hooks and repository mirrors.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 621 | new | `ReleaseAssets` | Published release tarballs and binaries table with target triple, SHA-256 digest, size and download count. | 26 |
| 622 | new | `SignatureCard` | GPG, SSH and Sigstore commit/tag verification card displaying signer identity, key fingerprint and trust level. | 57, 71 |
| 623 | new | `SbomBrowser` | Software bill-of-materials (`SPDX`/`CycloneDX`) component tree with PURL, supplier and hash columns. | 94 |
| 624 | new | `ProvenanceCard` | SLSA build attestation inspector verifying builder ID, source repo URI, commit digest and reproducibility flag. | 57, 71 |
| 625 | new | `SecretScanAlerts` | Leaked-credential findings table showing pattern kind, commit hash, file line, revocation state and bypass reason. | 26, 71 |
| 626 | new | `HookRunner` | Pre-commit and pre-push hook execution list showing per-hook runtime, modified-files warning and skip key. | 26, 76 |
| 627 | new | `MirrorStatus` | Upstream and downstream Git remotes table tracking push/fetch URLs, last sync age and ref divergence. | 26 |
| 628 | new | `BundleInspector` | Offline `.bundle` archive card listing prerequisite commits, contained refs and pack byte size. | 57, 97 |
| 629 | new | `PackfileStats` | `.git/objects/pack` analyzer charting loose vs packed objects, delta chain depths and `gc` savings estimate. | 45, 57 |
| 630 | new | `BackportMatrix` | Maintenance release-branches grid (`v1.2`, `v1.3`, `v2.0`) tracking cherry-pick status per bugfix PR. | 26, 121 |

## 65. Debugger execution views

New widgets in `zui.dev` for reverse debugging, signals, SIMD lanes, memory watchpoints and async tasks.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 631 | new | `StepTimeline` | Time-travel / reverse-debugging scrubber marking executed calls, branches, syscalls and bookmark snapshots. | 100, 370 |
| 632 | new | `SignalTable` | POSIX signals configuration table (`SIGINT`, `SIGSEGV`, `SIGPIPE`) with `stop`, `print` and `pass` toggles. | 26, 39 |
| 633 | new | `SimdRegisters` | Vector register inspector (`XMM`/`YMM`/`ZMM`/`NEON`) switchable across `u8`, `i32`, `f32` and `f64` lane views. | 26, 68 |
| 634 | new | `FpuStateCard` | Floating-point control/status flags (`NaN`, `denorm`, `overflow`, rounding mode) and scalar FP register table. | 57, 97 |
| 635 | new | `StackLayoutView` | Active stack-frame byte diagram showing return address, saved frame pointer, locals, red zone and canary. | 68, 254 |
| 636 | new | `WatchpointList` | Hardware data-breakpoint table (`read`, `write`, `rw`) showing watched address range, byte mask and hit count. | 26 |
| 637 | new | `SourceAsmSplit` | Interleaved and side-by-side source-to-instruction pane highlighting corresponding lines on cursor move. | 54, 65 |
| 638 | new | `ExceptionCard` | Unhandled panic/exception banner displaying type, message, unwind depth and catchpoint toggle. | 57, 72 |
| 639 | new | `CoreThreadMatrix` | CPU-core by OS-thread grid coloring running, runnable, mutex-blocked and I/O-waiting states. | 104, 121 |
| 640 | new | `AsyncTaskTree` | Cooperative async tasks and futures tree showing poll count, awaited resource, wake source and age. | 28, 94 |

## 66. Compiler IR and verification

New widgets in `zui.dev` for compilation passes, SSA graphs, link maps, ABI checks and property testing.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 641 | new | `IrPassDiff` | Compiler optimization pipeline viewer diffing IR before and after each selected lowering or optimization pass. | 22, 66 |
| 642 | new | `CfgGraph` | Basic-block control-flow graph drawing entry, branch true/false edges, loop back-edges and dominators. | 41, 126 |
| 643 | new | `ComptimeTrace` | Compile-time evaluation call tree showing memoized generic instantiations, quota count and value result. | 28, 65 |
| 644 | new | `SymbolDemangler` | Mangled-to-demangled symbol inspector breaking down namespace, generic args, ABI tag and calling convention. | 57, 65 |
| 645 | new | `RelocationTable` | Object-file relocations list (`R_X86_64_PLT32`, `ARM64_RELOC`) linking section offset, symbol and addend. | 26, 68 |
| 646 | new | `DwarfBrowser` | DWARF debug-info DIE tree (`DW_TAG_subprogram`, `DW_TAG_structure_type`) with source line mapping. | 28, 68 |
| 647 | new | `LinkerMapView` | Linker map treemap and table attributing final binary bytes to archives, object files and sections. | 26, 109 |
| 648 | new | `AbiCheckTable` | Shared-library ABI compatibility table flagging struct size shifts, vtable reordering and symbol versioning. | 26, 71 |
| 649 | new | `PropertyShrinkView` | Property-test counterexample shrink trail stepping from initial failing random input to minimal reproducer. | 66, 77 |
| 650 | new | `ProofObligations` | Formal verification assertions table (`precondition`, `loop invariant`, `bounds`) with solver verdict and time. | 26, 71 |

## 67. Hardware counters and profiling

New widgets in `zui.dev` for PMU counters, cache misses, lock contention, allocators and GPU kernels.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 651 | new | `PmuCounters` | Hardware performance-counter tile set (`IPC`, branch miss `%`, `L1`/`LLC` miss rate, stalled cycles). | 45, 80 |
| 652 | new | `CacheLineView` | Struct and array cache-line occupancy map flagging false-sharing hot fields across `64B` boundaries. | 68, 254 |
| 653 | new | `BranchHotspots` | Disassembly annotated with branch misprediction rates, loop trip counts and sampled cycle shares. | 45, 65 |
| 654 | new | `LockContentionTable` | Mutex and rwlock contention table ranking wait time, acquisition count, max hold duration and top waiter. | 26, 45 |
| 655 | new | `OffCpuFlame` | Blocked/off-CPU wait-time icicle view attributing sleep duration to futex, disk I/O, socket and scheduler. | 125, 217 |
| 656 | new | `IoLatencyGrid` | Block and syscall I/O latency heat histogram over time buckets (`1us` to `1s`). | 103, 104 |
| 657 | new | `ArenaInspector` | Arena, slab and pool allocator strip showing chunk utilization, fragmentation holes and high-water mark. | 45, 68 |
| 658 | new | `LeakSuspects` | Monotonically growing allocation sites table with retention ratio, sample backtrace and age histogram. | 26, 47 |
| 659 | new | `FramePacingBar` | Real-time frame budget timeline (`16.6ms` / `8.3ms`) coloring update, layout, render and flush slices. | 45, 124 |
| 660 | new | `GpuKernelTimeline` | Compute stream and queue waterfall showing kernel launches, host-device transfers and occupancy `%`. | 124 |

## 68. Build caches and test suites

New widgets in `zui.dev` for remote build caches, flaky tests, snapshots, mutation scores and sandboxes.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 661 | new | `CacheStatsCard` | Build/artifact cache summary showing hit ratio, saved CPU minutes, remote bandwidth and eviction rate. | 45, 80 |
| 662 | new | `BuildWorkerList` | Distributed compile/CI worker pool showing active target, CPU load, OS triple and queue depth. | 26, 45 |
| 663 | new | `CompilerTimings` | Per-phase compilation breakdown bars (`parse`, `sema`, `codegen`, `llvm`, `link`) sorted by slowest unit. | 48, 94 |
| 664 | new | `FlakyTestTable` | Intermittent test tracker displaying pass/fail history squares, flake rate `%`, quarantine flag and last error. | 26, 121 |
| 665 | new | `SnapshotReview` | Golden/snapshot test diff reviewer with side-by-side expected vs actual output and `accept`/`reject` keys. | 40, 66 |
| 666 | new | `MutationScoreCard` | Mutation testing summary listing killed, survived and timed-out mutants with unguarded diff preview. | 45, 66 |
| 667 | new | `CoverageDiffView` | PR patch-coverage gutter view highlighting newly added executable lines that lack test hits. | 65, 66 |
| 668 | new | `TestShardMatrix` | Parallel test-shard balance bars comparing shard wall times, test counts and straggler skew. | 48 |
| 669 | new | `FixtureInspector` | Test fixture setup/teardown dependency tree with per-fixture duration and temp-dir path preview. | 28 |
| 670 | new | `ReproCommandCard` | Copyable minimal reproduction card packaging seed, env vars, target filter and exact CLI invocation. | 57, 65 |

## 69. Cluster and orchestrator views

New widgets in `zui.ops` for cluster nodes, daemonsets, persistent volumes, autoscalers and event streams.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 671 | new | `NodeAllocatable` | Cluster node capacity bars comparing allocatable, requested, actual used and cordoned/taint status. | 26, 45 |
| 672 | new | `WorkloadTree` | Namespace -> deployment -> replicaset -> pod -> container hierarchy with ready counts and restart badges. | 71, 94 |
| 673 | new | `PvcVolumeList` | Persistent volume claims table showing storage class, access mode, bound PV, used `%` and snapshot age. | 26, 45 |
| 674 | new | `HpaScalerCard` | Horizontal/vertical autoscaler card plotting current vs target replica count, metric triggers and cooldown. | 45, 57 |
| 675 | new | `DaemonsetGrid` | Node-by-daemonset rollout matrix highlighting missing, pending, outdated and healthy system agents. | 104, 121 |
| 676 | new | `NetworkPolicyMap` | Pod-selector ingress/egress allow matrix verifying permitted port paths between workload tiers. | 26, 126 |
| 677 | new | `ConfigDiffCard` | Live ConfigMap or environment revision diff highlighting keys changed since last workload restart. | 57, 66 |
| 678 | new | `ClusterEventStream` | Deduplicated orchestrator warning/normal events table with occurrence count, first/last seen and object ref. | 26, 69 |
| 679 | new | `ProbeHealthList` | Liveness, readiness and startup probe table showing endpoint, interval, failure threshold and last code. | 26, 71 |
| 680 | new | `ResourceQuotaTable` | Namespace CPU, memory, GPU and object-count quota table with hard limits and request utilization bars. | 26, 45 |

## 70. Incident response and chaos

New widgets in `zui.ops` for incident war-rooms, alert correlation, postmortems, maintenance windows and chaos faults.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 681 | new | `IncidentTimeline` | Multi-source war-room timeline interleaving alerts, deploys, chat pins, status updates and mitigations. | 71, 100 |
| 682 | new | `ResponderRoster` | Active incident roles card (`Commander`, `Comms`, `Ops Lead`, `Scribe`) with paging state and handoff time. | 57, 197 |
| 683 | new | `EscalationLadder` | Tiered paging policy view showing primary, secondary and manager steps with ack timeout countdowns. | 77, 166 |
| 684 | new | `AlertCorrelation` | Grouped alert-storm cluster linking symptom alerts to a shared upstream deploy or host root cause. | 95, 126 |
| 685 | new | `StatusPageEditor` | Public status-page composer setting component severities (`operational`..`major_outage`) and subscriber note. | 35, 83 |
| 686 | new | `PostmortemActions` | Follow-up remediation tracker classifying `prevent`, `detect` and `mitigate` items with owner and SLA due date. | 26, 71 |
| 687 | new | `ChaosExperimentCard` | Fault-injection control card (`latency`, `packet_loss`, `pod_kill`) with blast-radius guard, abort key and timer. | 40, 57 |
| 688 | new | `DependencyHealthGraph` | Service call topology colored by real-time error rate, p99 latency and degraded downstream edges. | 71, 126 |
| 689 | new | `MaintenanceCalendar` | Planned change-freeze and maintenance-window schedule flagging overlapping risky deployments. | 111, 115 |
| 690 | new | `PagerSilenceList` | Active alert mute rules table showing matcher labels, creator, reason ticket and expiry countdown. | 26, 166 |

## 71. GitOps and progressive delivery

New widgets in `zui.ops` for GitOps reconciliation, canary metrics, traffic splits, blue/green swaps and artifact promotion.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 691 | new | `GitopsSyncTree` | Reconciled resource tree coloring `Synced`/`OutOfSync` drift alongside `Healthy`/`Progressing` state. | 71, 94 |
| 692 | new | `CanaryScorecard` | Canary vs baseline metric comparison (`5xx %`, `p99 ms`, CPU) with automated promote/rollback verdict bar. | 45, 57 |
| 693 | new | `TrafficSplitBar` | Weighted routing proportion slider/bar (`90% stable / 10% canary / shadow`) with live RPS readout. | 38, 45 |
| 694 | new | `BlueGreenSwitch` | Dual-environment slot card comparing active `Blue` and staged `Green` versions, health probes and swap action. | 40, 54 |
| 695 | new | `EnvironmentMatrix` | Services-by-environments (`dev`, `staging`, `eu-prod`, `us-prod`) grid showing deployed version and age. | 26, 121 |
| 696 | new | `FreezeBanner` | Deploy-window lock strip displaying active freeze policy, exception approvers and emergency-override key. | 71, 194 |
| 697 | new | `ArtifactPromotion` | Immutable digest pipeline (`build -> staging -> prod`) showing provenance checks and approval gates. | 71, 77 |
| 698 | new | `StateLockList` | Infrastructure state locks table (`Terraform`/`Pulumi`) showing holder, operation, acquired age and force-unlock. | 26, 166 |
| 699 | new | `DriftReportList` | Out-of-band cloud resource mutations table diffing declared IaC attributes against live provider state. | 26, 66 |
| 700 | new | `SecretRotationTable` | Managed credentials table tracking rotation cadence, last rotated age, next window and dual-key overlap. | 26, 166 |

## 72. IAM, compliance and FinOps

New widgets in `zui.ops` for RBAC policies, cloud waste, reservations, compliance frameworks and carbon telemetry.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 701 | new | `RbacMatrix` | Roles-by-permissions access grid (`read`, `write`, `delete`, `admin`) marking direct vs inherited grants. | 26, 104 |
| 702 | new | `IamPolicyView` | Policy statement inspector highlighting `Allow`/`Deny`, wildcard `*` warnings, principals and condition keys. | 67, 71 |
| 703 | new | `AccessRequestQueue` | Just-in-time privilege elevation inbox showing requester, target role, duration, ticket link and approve/deny. | 26, 40 |
| 704 | new | `SessionAuditList` | Interactive bastion/kubectl sessions table with user, target host, command count, duration and terminate key. | 26 |
| 705 | new | `ComplianceChecklist` | Benchmark controls table (`SOC2`, `CIS`, `ISO-27001`) rolling up passing, failing and waived evidence checks. | 26, 45 |
| 706 | new | `UnitEconomicsCard` | Efficiency card correlating cloud spend per `1k` requests, per tenant or per GB ingested with trend sparklines. | 47, 57 |
| 707 | new | `IdleResourcesList` | Unattached volumes, idle load balancers and oversized instances ranked by reclaimable monthly savings. | 26 |
| 708 | new | `ReservationCoverage` | Committed-use / savings-plan coverage and utilization bars alongside on-demand spillover share. | 45, 48 |
| 709 | new | `TagComplianceTable` | Resource tagging audit (`owner`, `cost-center`, `env`) scoring coverage `%` by account and service. | 26, 45 |
| 710 | new | `CarbonFootprintCard` | Regional workload power (`kWh`) and grid carbon intensity (`gCO2eq/kWh`) breakdown with low-carbon window hint. | 48, 57 |

## 73. Relational storage internals

New widgets in `zui.db` for WAL replication, buffer caches, B-tree pages, MVCC snapshots and partitioning.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 711 | new | `WalMonitor` | Write-ahead log LSN rate, archived/unarchived segment count, checkpoint distance and disk reserve bar. | 45, 80 |
| 712 | new | `BufferCacheMap` | Shared buffer-pool breakdown showing dirty pages, pinned count, cache hit ratio `%` and top cached relations. | 26, 45 |
| 713 | new | `BtreePageInspector` | Index/heap page layout diagram showing header, line pointers, free-space hole, fillfactor and tuple keys. | 68, 254 |
| 714 | new | `DeadlockGraph` | Wait-for transaction cycle viewer showing blocked PIDs, held lock modes, victim marker and SQL snippets. | 72, 126 |
| 715 | new | `TransactionList` | Active transactions table sorted by age, `xid` wraparound distance, state (`idle in tx`) and cancel action. | 26, 71 |
| 716 | new | `ReplicationSlots` | Logical and physical slots table tracking active flag, retained WAL bytes, confirmed flush LSN and lag. | 26, 45 |
| 717 | new | `TablePartitions` | Range/list/hash child partitions tree showing boundary expressions, row counts, sizes and detach status. | 94 |
| 718 | new | `ConstraintList` | Primary, foreign, unique and `CHECK` constraints table with validation state, referenced table and `ON DELETE`. | 26 |
| 719 | new | `TriggerList` | Table triggers and stored routines table displaying timing (`BEFORE`/`AFTER`), events, enabled state and body. | 26, 65 |
| 720 | new | `SequenceMonitor` | Auto-increment and sequence exhaustion table ranking `%` of `i32`/`i64` max consumed and burn rate. | 26, 45 |

## 74. Distributed KV and search

New widgets in `zui.db` for Raft consensus, hash rings, LSM compaction, search inverted indexes and caches.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 721 | new | `RaftClusterCard` | Consensus group card showing leader, term, commit index, peer match indexes and election-timeout bars. | 26, 57 |
| 722 | new | `HashRingView` | Consistent-hashing token ring plotting virtual-node ownership shares, hot-shard skew and rebalancing moves. | 49, 107 |
| 723 | new | `LsmLevels` | LSM-tree level ladder (`L0`..`L6`) showing SSTable counts, byte amplification, target budgets and compactions. | 45, 48 |
| 724 | new | `CompactionQueue` | Background compaction/merge jobs table with input/output sizes, throughput MB/s and write-stall alerts. | 26, 45 |
| 725 | new | `TtlHistogram` | Keyspace expiration distribution buckets alongside eviction rate, expired/s and memory-policy badge. | 80, 103 |
| 726 | new | `HotKeyTracker` | Top-K accessed keys and prefixes ranked by ops/s, bandwidth share and slot concentration warning. | 26, 45 |
| 727 | new | `ShardAllocationGrid` | Search/NoSQL index shards-by-nodes matrix coloring primaries, replicas, relocating and unassigned shards. | 104, 121 |
| 728 | new | `AnalyzerPreview` | Full-text search tokenizer pipeline showing char filters, tokens, positions, stems and stopword drops live. | 52, 65 |
| 729 | new | `TimeSeriesChunks` | Hypertable/TSDB chunk timeline showing compressed vs uncompressed ratios, retention cutoff and tiering. | 45, 100 |
| 730 | new | `CacheTierMeter` | Multi-tier L1 RAM / L2 NVMe / L3 object-store hit waterfall with latency and cost-per-read readout. | 45, 48 |

## 75. Streaming, ETL and lakehouse

New widgets in `zui.db` for CDC connectors, DAG backfills, schema registries, data quality and Iceberg/Delta snapshots.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 731 | new | `CdcConnectors` | Change-data-capture connectors table tracking source LSN, snapshot progress, events/s and task health. | 26, 45 |
| 732 | new | `SchemaRegistryBrowser` | Versioned topic schemas (`Avro`/`Protobuf`/`JSON`) showing compatibility mode and subject revision diff. | 66, 206 |
| 733 | new | `PipelineRunGrid` | Scheduled ETL/dbt DAG runs-by-date matrix coloring success, retry, SLA miss and upstream-failed cells. | 104, 121 |
| 734 | new | `BackfillProgress` | Historical partition backfill tracker with date-chunk completion grid, worker concurrency and ETA readout. | 45, 104 |
| 735 | new | `DataQualityCard` | Table assertions scorecard (`not_null`, `unique`, `freshness`, `row_count_drift`) with failing-row sample query. | 45, 57 |
| 736 | new | `FreshnessMatrix` | Source and mart tables ranked by last-loaded timestamp against expected cadence and staleness SLA. | 26, 166 |
| 737 | new | `LakehouseSnapshots` | Iceberg/Delta table time-travel log listing snapshot ID, operation (`append`/`overwrite`), added files and rows. | 26 |
| 738 | new | `SmallFilesGauge` | Partition file-size distribution flagging small-file fragmentation and estimated bin-pack compaction gain. | 45, 103 |
| 739 | new | `WatermarkTimeline` | Stream-processing event-time vs processing-time lag plot showing late-event drops and window closures. | 49, 181 |
| 740 | new | `WarehouseCredits` | Compute-warehouse credit burn by query tag, auto-suspend idle ratio and spill-to-remote-storage warning. | 48, 80 |

## 76. SQL workbench and data catalog

New widgets in `zui.db` for query parameters, column profiling, visual joins, masking policies and saved queries.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 741 | new | `QueryParamsBar` | Typed bind-parameter editor (`$1`, `:start_date`, `:tenant_id`) above a SQL pane with preset profiles. | 83, 93 |
| 742 | new | `ColumnProfiler` | Result-set column summary cards showing null `%`, distinct count, min/max, top values and mini histogram. | 57, 103 |
| 743 | new | `ResultDiffView` | Query-result comparison grid keying rows by primary key to highlight value deltas between two runs or envs. | 26, 66 |
| 744 | new | `JoinBuilder` | Visual table-join list pairing left/right keys, join type (`INNER`/`LEFT`/`FULL`) and cardinality hint. | 35, 93 |
| 745 | new | `ImportWizardCard` | CSV/JSON/Parquet table-loader previewing inferred column types, nullable flags, coercion errors and target DDL. | 26, 201 |
| 746 | new | `ExportFormatBar` | Result export configurator (`CSV`, `JSONL`, `SQL INSERT`, `Markdown`) with delimiter, null-token and limit controls. | 35, 39 |
| 747 | new | `DataDictionary` | Searchable business catalog pairing technical column names, PII classification, steward owner and description. | 26, 71 |
| 748 | new | `MaskingRulesList` | Dynamic data-masking and row-level-security policies table showing role exemptions and masked preview. | 26, 71 |
| 749 | new | `SavedQueriesTree` | Shared and personal SQL snippets tree with folder tags, bind-variable badges and last-run duration. | 28, 65 |
| 750 | new | `TransactionBar` | Interactive SQL session banner showing `BEGIN`/`COMMIT`/`ROLLBACK` controls, isolation level and dirty row count. | 40, 71 |

## 77. Routing, VPN and wireless

New widgets in `zui.net` for BGP peers, WireGuard tunnels, Wi-Fi channels, subnet maps and multicast groups.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 751 | new | `RoutingTable` | Kernel and VRF RIB/FIB table (`destination`, `gateway`, `iface`, `metric`, `proto`) with longest-prefix match test. | 26, 336 |
| 752 | new | `BgpPeersList` | BGP neighbor sessions table showing ASN, state (`Established`), prefixes received/advertised and flap uptime. | 26, 71 |
| 753 | new | `WireguardPeers` | VPN tunnel peers card displaying public key prefix, endpoint, allowed IPs, latest handshake age and rx/tx bytes. | 26, 166 |
| 754 | new | `ArpNeighborTable` | IPv4 ARP and IPv6 NDP neighbor cache showing IP, MAC vendor OUI, interface and reachability state. | 26 |
| 755 | new | `VlanTrunkMap` | Switch port-by-VLAN tagging matrix (`U` untagged, `T` tagged, `PVID`, blocked) with link speed badges. | 26, 121 |
| 756 | new | `SubnetMap` | Visual CIDR address-space block bar showing allocated child subnets, free gaps and utilization `%`. | 45, 337 |
| 757 | new | `DhcpLeases` | Active DHCP pool leases table with client hostname, MAC, IP, remaining lease bar and static-pin flag. | 26, 45 |
| 758 | new | `WifiScanner` | `2.4`/`5`/`6 GHz` SSID and channel occupancy view plotting RSSI `dBm` bars, width (`20..160MHz`) and security. | 26, 49 |
| 759 | new | `QosQueues` | Traffic-control (`tc`/`fq_codel`/`HTB`) class tree showing rate/ceil, backlog packets, drops and ECN marks. | 45, 94 |
| 760 | new | `MulticastGroups` | Joined IGMP/MLD multicast memberships and stream bitrates per interface and source address. | 26 |

## 78. Edge, HTTP/3 and service mesh

New widgets in `zui.net` for CDN caches, QUIC streams, mTLS meshes, GraphQL federation and SSE/WebSocket inspectors.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 761 | new | `QuicStreamsView` | Multiplexed HTTP/3 QUIC connection pane tracking stream IDs, congestion window, RTT, packet loss and 0-RTT flag. | 26, 47 |
| 762 | new | `CdnCacheCard` | Edge PoP cache-status breakdown (`HIT`, `MISS`, `STALE`, `REVALIDATED`), TTL distribution and purge key. | 45, 48 |
| 763 | new | `MeshMtlsMatrix` | Service-to-service mTLS identity matrix verifying SPIFFE principal pairs, protocol and policy verdict. | 26, 121 |
| 764 | new | `RetryBudgetMeter` | Client-side retry amplification gauge comparing primary requests, retry ratio `%` and circuit-open trips. | 45, 80 |
| 765 | new | `LoadBalancerPools` | L4/L7 pool members table showing algorithm (`ewma`/`least_conn`), active conns, health check and drain switch. | 26, 39 |
| 766 | new | `SseEventViewer` | Server-Sent Events stream inspector decoding `event:`, `id:`, `retry:` and folding JSON `data:` payloads. | 67, 69 |
| 767 | new | `WebsocketFrames` | Bidirectional WebSocket frame log (`TEXT`, `BIN`, `PING`, `CLOSE`) with opcode, mask flag, size and payload pane. | 26, 68 |
| 768 | new | `OpenapiExplorer` | OpenAPI path-and-operation tree with parameter schema summary, auth scopes and try-request trigger. | 28, 206 |
| 769 | new | `GraphqlTraceCard` | Per-resolver execution waterfall revealing N+1 resolver fan-out, subgraph hops and field error paths. | 124, 388 |
| 770 | new | `MockRoutesList` | Local HTTP stub/fault-injection rules table mapping path patterns to status code, fixed delay and fixture body. | 26, 39 |

## 79. Threat detection and crypto

New widgets in `zui.net` for WAF blocks, IDS alerts, SSH/PGP keyrings, OAuth flows and certificate transparency.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 771 | new | `WafEventsList` | Web-application firewall block/challenge log grouping OWASP rule ID, client ASN, matched payload and action. | 26, 71 |
| 772 | new | `IdsAlertStream` | Network intrusion alerts (`Suricata`/`Zeek` style) with severity, flow tuple, signature category and PCAP jump. | 26, 71 |
| 773 | new | `IpReputationCard` | Source IP enrichment card displaying ASN, GeoIP country, reverse DNS, abuse score and blocklist hits. | 57, 71 |
| 774 | new | `KeyringBrowser` | SSH, PGP and age keys inventory showing algorithm (`Ed25519`/`RSA`), fingerprint, subkeys, expiry and trust. | 26, 71 |
| 775 | new | `CertChainTree` | Root -> intermediate -> leaf X.509 trust tree checking validity dates, SANs, key usage and OCSP/CRL status. | 28, 71 |
| 776 | new | `CtLogMonitor` | Certificate Transparency watch table flagging newly issued certificates matching monitored domains. | 26, 71 |
| 777 | new | `OauthFlowView` | Step-by-step OAuth2 / OIDC PKCE debugger showing authorize redirect, code exchange, scopes and token claims. | 77, 282 |
| 778 | new | `CspPolicyView` | Content-Security-Policy directive analyzer flagging `unsafe-inline`, broad wildcards and violation report counts. | 26, 71 |
| 779 | new | `DnssecChain` | `DNSKEY`, `DS` and `RRSIG` chain-of-trust verifier from root `.` to TLD to authoritative zone records. | 71, 77 |
| 780 | new | `PortKnockStatus` | Ephemeral Bastion / Single-Packet-Authorization lease card with source IP, open window countdown and revoke key. | 57, 166 |

## 80. OS internals and storage pools

New widgets in `zui.sys` for interrupts, eBPF programs, sysctl tunables, ZFS/RAID pools and memory pressure.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 781 | new | `IrqMatrix` | Hardware interrupts-by-CPU-core rate grid highlighting unbalanced IRQ affinity and softirq spikes. | 26, 104 |
| 782 | new | `KernelModules` | Loaded kernel modules (`lsmod`/`kext`) table showing memory size, refcount, reverse users and taint flags. | 26, 71 |
| 783 | new | `SysctlEditor` | Hierarchical kernel parameter browser (`net.*`, `vm.*`, `fs.*`) marking modified-from-default runtime values. | 28, 93 |
| 784 | new | `EbpfPrograms` | Attached eBPF programs and maps table showing hook type (`XDP`/`kprobe`/`tracepoint`), JIT bytes and map usage. | 26, 45 |
| 785 | new | `PsiPressureMeters` | Linux Pressure Stall Information (`CPU`, `memory`, `I/O`) `some`/`full` `10s`/`60s`/`300s` stall gauges. | 45, 47 |
| 786 | new | `SlabTopTable` | Kernel slab cache table (`dentry`, `inode_cache`, `kmalloc`) ranked by active objects, slab size and utilization. | 26, 45 |
| 787 | new | `ZfsPoolTree` | Storage pool vdev hierarchy (`mirror`, `raidz2`, `cache`, `log`) with scrub progress, checksum errors and state. | 45, 94 |
| 788 | new | `RaidStatusCard` | `mdadm`/NVMe RAID array card displaying level, sync/rebuild progress bar, chunk size and `[UU_U]` disk slots. | 45, 57 |
| 789 | new | `LvmVolumeMap` | Physical volumes -> volume groups -> thin pools -> logical volumes capacity bars and extent allocation map. | 45, 94 |
| 790 | new | `IpcResources` | Shared-memory segments, message queues, semaphores and Unix domain sockets table with owner PID and bytes. | 26 |

## 81. Power, desktop and peripherals

New widgets in `zui.sys` for CPU governors, thermal zones, displays, Bluetooth, logins and boot profiling.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 791 | new | `CpuFreqBars` | Per-core clock frequency and P-state/E-core bars with governor selector (`performance`, `schedutil`, `powersave`). | 35, 45 |
| 792 | new | `ThermalZones` | Chassis thermal zones, trip-point thresholds, throttle flags and fan PWM duty-cycle curves. | 45, 49 |
| 793 | new | `PowerDrawCard` | Package, core, GPU, DRAM and peripheral wattage breakdown (`RAPL`/`powermetrics`) with energy sparkline. | 47, 48 |
| 794 | new | `DisplayTopology` | Connected monitors layout canvas showing resolution, refresh Hz, HiDPI scale, rotation and primary badge. | 41, 57 |
| 795 | new | `BluetoothDevices` | Paired and discovered Bluetooth controllers/peripherals with RSSI, codec/profile, battery `%` and connect toggle. | 26, 39 |
| 796 | new | `InputDevicesList` | Keyboards, pointers and gamepads (`evdev`/HID) table showing polling rate, repeat settings and live button state. | 26 |
| 797 | new | `PrintQueue` | CUPS/IPP print jobs and printers table with paper/ink alerts, page progress and pause or cancel actions. | 26, 71 |
| 798 | new | `BootBlameChart` | System boot critical-chain waterfall ranking init units and firmware/kernel/userspace phase durations. | 48, 124 |
| 799 | new | `LoginSessions` | Active TTY, SSH and graphical user sessions (`loginctl`/`who`) with seat, idle duration, remote host and lock state. | 26 |
| 800 | new | `CronTimersTable` | Unified system `systemd.timer` / `launchd` / `cron` schedule table showing last exit status and next trigger countdown. | 26, 166 |

## 82. Embedded, buses and robotics

New widgets in `zui.sys` for logic analyzers, serial/CAN/I2C buses, GPIO pins, firmware partitions and RTOS tasks.

| Wave | Kind | What | Scope | After |
| --- | --- | --- | --- | --- |
| 801 | new | `GpioPinout` | Dual-row 40-pin / MCU header diagram coloring `IN`/`OUT`/`PWM`/`I2C`/`SPI` modes, pull resistors and live logic level. | 51, 71 |
| 802 | new | `LogicAnalyzer` | Multi-channel digital timing waveform with protocol-decode annotations, trigger edge marker and delta-time cursors. | 49, 124 |
| 803 | new | `UartConsole` | Serial port monitor pairing baud/parity status bar, timestamped hex+ASCII RX/TX split and line-ending selector. | 54, 68 |
| 804 | new | `I2cAddressGrid` | `0x03..0x77` 7-bit I2C bus scan matrix marking ACKed addresses, reserved ranges and known sensor part names. | 51, 104 |
| 805 | new | `CanBusMonitor` | Live CAN / CAN-FD frame table grouped by arbitration ID with period `ms`, byte-change highlights and DBC signals. | 26, 68 |
| 806 | new | `ModbusRegisters` | Coils, discrete inputs, input and holding registers inspector decoding scaled engineering units and endianness. | 26, 68 |
| 807 | new | `FlashPartitionMap` | Embedded flash/MTD layout bar (`bootloader`, `env`, `slot_a`, `slot_b`, `nvs`) with wear count and OTA active flag. | 45, 254 |
| 808 | new | `RtosTasks` | Real-time OS task table (`FreeRTOS`/`Zephyr`) showing priority, state, stack high-water mark gauge and CPU `%`. | 26, 45 |
| 809 | new | `RosTopicList` | Robotics pub/sub topics and nodes table displaying message type, publish Hz, bandwidth, QoS and echo preview. | 26, 98 |
| 810 | new | `WatchdogCard` | Hardware watchdog and brownout-reset card showing last reset cause, timeout window, kick age and panic counter. | 45, 57 |

## Decisions to make on the way

| Wave | Question |
| --- | --- |
| 129 | It keeps a history of output, and only `TextInput` and `TextArea` may allocate. Settled: a ring of rows in memory the caller gives, as `LogView` does |
| 119 | Kitty and sixel images bypass the cell diff, which the constitution makes non-negotiable. Settled: `Image` draws half blocks only |
| 157, 160 | Only `TextInput` and `TextArea` may allocate. Settled: `StreamingMarkdown` and `PromptComposer` own their text too, since it grows without a limit known beforehand. Drawing them does not allocate |
| 130 | Windows needs ConPTY, a second implementation. Settled: Linux and macOS only for now, see the gaps |
