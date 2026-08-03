//! zui — a terminal UI library for Zig.
//!
//! Rendering is inspired by Ratatui: widgets draw into a cell `Buffer`
//! over `Rect` areas computed by constraint-based layout, and only the
//! diff between frames is written to the terminal.
//!
//! The runtime is inspired by Bubbletea: you provide a model with
//! `update` (handle an `Event`, return a `Cmd`) and `view` (draw into a
//! `Frame`), and `run` owns the event loop. See `app.zig` for a sketch.

const std = @import("std");

// Style
pub const style = @import("style.zig");
pub const Color = style.Color;
pub const Modifier = style.Modifier;
pub const Style = style.Style;

// Geometry & layout
pub const geometry = @import("geometry.zig");
pub const Rect = geometry.Rect;
pub const Size = geometry.Size;
pub const Position = geometry.Position;
pub const Margin = geometry.Margin;
pub const Direction = geometry.Direction;
pub const Constraint = geometry.Constraint;
pub const split = geometry.split;

// Buffer
pub const buffer = @import("buffer.zig");
pub const Buffer = buffer.Buffer;
pub const Cell = buffer.Cell;

// Events
pub const event = @import("event.zig");
pub const Event = event.Event;
pub const Key = event.Key;
pub const parseKey = event.parseKey;

// Terminal backend
pub const terminal = @import("terminal.zig");
pub const Terminal = terminal.Terminal;

// Widgets
pub const widget = @import("widget.zig");
pub const Block = widget.Block;
pub const BorderSet = widget.BorderSet;
pub const Paragraph = widget.Paragraph;
pub const Alignment = widget.Alignment;
pub const List = widget.List;
pub const Gauge = widget.Gauge;

// App runtime
pub const app = @import("app.zig");
pub const Cmd = app.Cmd;
pub const Frame = app.Frame;
pub const RunOptions = app.RunOptions;
pub const run = app.run;

test {
    // Pull in the tests of every sub-module.
    std.testing.refAllDecls(@This());
}
