//! Built-in widgets.
//!
//! A widget is anything with a `render(self, area: Rect, buf: *Buffer)`
//! method — there is no interface to implement, so your own types work
//! exactly like these do. Stateful widgets additionally expose methods
//! that mutate them (`selectNext`, `handleKey`, `tick`), which you call
//! from `update` before the next `view`.

const ansi_text = @import("ansi_text.zig");
const barchart = @import("barchart.zig");
const block = @import("block.zig");
const breadcrumbs = @import("breadcrumbs.zig");
const button = @import("button.zig");
const canvas = @import("canvas.zig");
const field = @import("field.zig");
const gauge = @import("gauge.zig");
const key_hints = @import("key_hints.zig");
const key_menu = @import("key_menu.zig");
const key_values = @import("key_values.zig");
const line_gauge = @import("line_gauge.zig");
const list = @import("list.zig");
const multi_select = @import("multi_select.zig");
const number_input = @import("number_input.zig");
const overlay = @import("overlay.zig");
const paragraph = @import("paragraph.zig");
const prompt = @import("prompt.zig");
const scrollbar = @import("scrollbar.zig");
const select = @import("select.zig");
const slider = @import("slider.zig");
const sparkline = @import("sparkline.zig");
const spinner = @import("spinner.zig");
const switch_widget = @import("switch.zig");
const table = @import("table.zig");
const tabs = @import("tabs.zig");
const text_area = @import("text_area.zig");
const text_input = @import("text_input.zig");
const toggle = @import("toggle.zig");
const tree = @import("tree.zig");

pub const Block = block.Block;
pub const Title = block.Title;
pub const Padding = block.Padding;
pub const BorderSet = block.BorderSet;
pub const Sides = block.Sides;
pub const Span = block.Span;

pub const Paragraph = paragraph.Paragraph;
pub const Alignment = paragraph.Alignment;

pub const AnsiText = ansi_text.AnsiText;

pub const List = list.List;
pub const ListEntry = list.ListEntry;
pub const ListSource = list.ListSource;
pub const Gauge = gauge.Gauge;
pub const Threshold = gauge.Threshold;
pub const Tabs = tabs.Tabs;
pub const Table = table.Table;
pub const TableColumn = table.TableColumn;
pub const TableSource = table.TableSource;
pub const TableSort = table.TableSort;
pub const TextInput = text_input.TextInput;
pub const Scrollbar = scrollbar.Scrollbar;
pub const Spinner = spinner.Spinner;
pub const Sparkline = sparkline.Sparkline;
pub const BarChart = barchart.BarChart;
pub const Bar = barchart.Bar;
pub const BarPart = barchart.BarPart;
pub const LineGauge = line_gauge.LineGauge;
pub const Canvas = canvas.Canvas;
pub const Chart = canvas.Chart;
pub const Dataset = canvas.Dataset;
pub const Axis = canvas.Axis;
pub const Samples = sparkline.Samples;
pub const Tree = tree.Tree;
pub const TreeNode = tree.TreeNode;
pub const Checkbox = toggle.Checkbox;
pub const RadioGroup = toggle.RadioGroup;
pub const Clear = overlay.Clear;
pub const Dialog = overlay.Dialog;
pub const KeyHints = key_hints.KeyHints;
pub const Hint = key_hints.Hint;
pub const KeyMenu = key_menu.KeyMenu;
pub const KeyValues = key_values.KeyValues;
pub const KeyValue = key_values.KeyValue;
pub const Breadcrumbs = breadcrumbs.Breadcrumbs;
pub const Prompt = prompt.Prompt;
pub const TextArea = text_area.TextArea;
pub const Button = button.Button;
pub const Switch = switch_widget.Switch;
pub const Select = select.Select;
pub const NumberInput = number_input.NumberInput;
pub const Slider = slider.Slider;
pub const MultiSelect = multi_select.MultiSelect;
pub const Field = field.Field;
pub const SpinnerFrames = spinner.Frames;

test {
    _ = ansi_text;
    _ = barchart;
    _ = block;
    _ = breadcrumbs;
    _ = button;
    _ = canvas;
    _ = field;
    _ = gauge;
    _ = key_hints;
    _ = key_menu;
    _ = key_values;
    _ = line_gauge;
    _ = list;
    _ = multi_select;
    _ = number_input;
    _ = overlay;
    _ = paragraph;
    _ = prompt;
    _ = scrollbar;
    _ = select;
    _ = slider;
    _ = sparkline;
    _ = spinner;
    _ = switch_widget;
    _ = table;
    _ = tabs;
    _ = text_area;
    _ = text_input;
    _ = toggle;
    _ = tree;
}
