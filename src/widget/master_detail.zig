//! `MasterDetail`: a list next to the record it selects, or one at a time
//! where there is no room for both.
//!
//! It only gives the areas and draws the line between them.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const MasterDetail = struct {
    /// Width of the list, when both are shown.
    master: geometry.Constraint = .{ .percentage = 35 },
    /// Both are shown from this width on.
    min_width: u16 = 60,
    /// Which one is shown alone, and has the focus.
    pane: Pane = .master,
    style: Style = Style.default.withDim(),

    pub const Pane = enum { master, detail };
    pub const Areas = struct { master: Rect = .{}, divider: Rect = .{}, detail: Rect = .{} };

    pub fn isSplit(self: MasterDetail, area: Rect) bool {
        return area.width >= @max(self.min_width, 3);
    }

    /// Empty for the one that is not shown.
    pub fn areas(self: MasterDetail, area: Rect) Areas {
        if (!self.isSplit(area)) return if (self.pane == .master) .{ .master = area } else .{ .detail = area };
        const parts = geometry.areas(3, area, .horizontal, .{ self.master, .{ .length = 1 }, .fill }, .{});
        return .{ .master = parts[0], .divider = parts[1], .detail = parts[2] };
    }

    /// Enter goes to the record, and Escape back to the list. Give the key to
    /// the widget in the pane first. Returns whether it was consumed.
    pub fn handleKey(self: *MasterDetail, key: Key) bool {
        if (self.pane == .master and key.is(.enter)) {
            self.pane = .detail;
        } else if (self.pane == .detail and key.is(.escape)) {
            self.pane = .master;
        } else return false;
        return true;
    }

    /// A left press goes to the pane under it. It is not consumed, so that
    /// the widget there gets it too.
    pub fn handleMouse(self: *MasterDetail, event: MouseEvent, area: Rect) void {
        if (!event.isLeft(.press)) return;
        const at = self.areas(area);
        if (at.master.contains(event.position())) self.pane = .master;
        if (at.detail.contains(event.position())) self.pane = .detail;
    }

    pub fn render(self: MasterDetail, area: Rect, buf: *Buffer) void {
        buf.fill(self.areas(area).divider, "│", self.style);
    }
};

test "two panes when wide, one when narrow" {
    const testing = std.testing;
    var view: MasterDetail = .{ .master = .{ .length = 5 }, .min_width = 12 };
    const wide: Rect = .init(0, 0, 14, 2);
    try testing.expectEqual(Rect.init(6, 0, 8, 2), view.areas(wide).detail);
    try @import("../testing.zig").expectRender(testing.allocator, 14, 1, view, "     │");
    const narrow: Rect = .init(0, 0, 11, 2);
    try testing.expectEqual(narrow, view.areas(narrow).master);
    try testing.expect(view.handleKey(.{ .code = .enter }));
    try testing.expectEqual(narrow, view.areas(narrow).detail);
    try testing.expect(!view.handleKey(.{ .code = .enter }));
    try testing.expect(view.handleKey(.{ .code = .escape }));
    view.handleMouse(.{ .col = 9, .row = 0, .button = .left, .action = .press }, wide);
    try testing.expectEqual(.detail, view.pane);
}
