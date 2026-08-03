//! Built-in widgets.
//!
//! A widget is anything with a `render(self, area: Rect, buf: *Buffer)`
//! method — there is no interface to implement, so your own types work
//! exactly like these do. Stateful widgets additionally expose methods
//! that mutate them (`selectNext`, `handleKey`, `tick`), which you call
//! from `update` before the next `view`.

const block = @import("block.zig");
const gauge = @import("gauge.zig");
const list = @import("list.zig");
const paragraph = @import("paragraph.zig");
const scrollbar = @import("scrollbar.zig");
const spinner = @import("spinner.zig");
const table = @import("table.zig");
const tabs = @import("tabs.zig");
const text_input = @import("text_input.zig");

pub const Block = block.Block;
pub const BorderSet = block.BorderSet;
pub const Sides = block.Sides;

pub const Paragraph = paragraph.Paragraph;
pub const Alignment = paragraph.Alignment;

pub const List = list.List;
pub const Gauge = gauge.Gauge;
pub const Tabs = tabs.Tabs;
pub const Table = table.Table;
pub const TextInput = text_input.TextInput;
pub const Scrollbar = scrollbar.Scrollbar;
pub const Spinner = spinner.Spinner;
pub const SpinnerFrames = spinner.Frames;

test {
    _ = block;
    _ = gauge;
    _ = list;
    _ = paragraph;
    _ = scrollbar;
    _ = spinner;
    _ = table;
    _ = tabs;
    _ = text_input;
}
