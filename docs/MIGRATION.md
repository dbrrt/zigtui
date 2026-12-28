# Moving to 1.0

What to change in code written for a version before 1.0. The compiler finds all of it except the points under [Behavior](#behavior).

## Renamed

| Before | Now |
| --- | --- |
| `open` in `Select`, `ComboBox`, `DatePicker`, `PathInput`, `Drawer`, `Alert` | `is_open` |
| `openPopup()`, `closePopup()` in `Select` and `DatePicker` | `open()`, `close()` |
| `Select.open_indicator`, `closed_indicator` | `open_symbol`, `closed_symbol` |
| `Field.required_marker` | `required_symbol` |
| `NumberInput.set()`, `Slider.set()` | `setValue()` |
| `Tabs.next()`, `previous()` | `selectNext()`, `selectPrevious()` |
| `MultiSelect.toggleAt()` | `toggle()` |
| `Toast.dismiss()` | `remove()` |
| `Kanban.scroll()` | `scrollToSelected()` |
| `MergeView.reveal()` | `scrollToCurrent()` |
| `Markdown.height()`, `Timeline.height()` | `lineCount()` |
| `Pager.findNext(.forward or .back, area)` | `find(.next or .previous, area)` |
| `Scrollbar.orientation` | `direction` |
| `RadioGroup.spacing` | `gap` |
| `Table.column_spacing`, `TreeTable.column_spacing` | `column_gap` |
| `KeyHints.gap` | `key_separator` |

## Changed types

| What | Now |
| --- | --- |
| `Cmd` | A union instead of an enum. `.none` and `.quit` stay the same. New cases suspend, copy, print, and run work in the background |
| `Event` | Has the new cases `mouse`, `paste` and `focus`. Add an `else` to a `switch` over it |
| `Constraint` | Has the new cases `ratio`, `max` and `weight` |
| `Bar.value`, `BarChart.max` | `i64`, so that bars can go below zero |
| `direction` in `BarChart`, `Gauge`, `RadioGroup`, `Slider` | `Direction`, the same type everywhere |
| `KeyHints.alignment`, `Block.title_alignment` | `Alignment`, the same type everywhere |
| `StatusGrid.symbol`, `Timeline.symbol` | Optional. Without one, each level has a sign of its own |
| `Toast.advance`, `Toast.duration_ms` | `u64`, as in `Clock` |
| `AnsiText.linkAt(area, pos)` | `linkAt(pos, area)`, as in `Markdown` |

## Behavior

- `Clock` and `Paginator` now start with `focused = true`, and `DataGrid` with `false`. The rule is in the [guide](GUIDE.md#input).
- `setText` and `clear` of `TextInput` and `TextArea` cannot be undone.
- A `StatTile` whose change is bad shows a `!`, so that it does not depend on color.
