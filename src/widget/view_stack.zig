//! `ViewStackOf`: screens on top of each other, with the way back shown
//! above.
//!
//! ```zig
//! const Screen = union(enum) { orders, order: u32 };
//! views: zui.ViewStackOf(Screen) = .init(.orders, "Orders"),
//!
//! self.views.push(.{ .order = 42 }, "Order 42", self.focus.index);
//! if (self.views.handleKey(key)) |focus| self.focus.set(focus);
//! ```

const Breadcrumbs = @import("breadcrumbs.zig").Breadcrumbs;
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

pub fn ViewStackOf(comptime View: type) type {
    return struct {
        views: [max_views]View = undefined,
        titles: [max_views][]const u8 = undefined,
        /// What had the focus on each when the next one opened.
        focus: [max_views]usize = @splat(0),
        len: usize = 0,
        crumbs: Breadcrumbs = .{ .items = &.{}, .ellipsis = "…" },

        const Self = @This();

        /// One more replaces the topmost.
        pub const max_views = 16;

        pub fn init(view: View, title: []const u8) Self {
            var self: Self = .{};
            self.views[0] = view;
            self.titles[0] = title;
            self.len = 1;
            return self;
        }

        pub fn current(self: *const Self) View {
            return self.views[self.len - 1];
        }

        /// Opens a view. `focus` is the number of what has the focus now, to
        /// get it back. `title` must stay valid.
        pub fn push(self: *Self, view: View, title: []const u8, focus: usize) void {
            if (self.len < max_views) {
                self.focus[self.len - 1] = focus;
                self.len += 1;
            }
            self.views[self.len - 1] = view;
            self.titles[self.len - 1] = title;
        }

        /// Goes back by one, and returns what had the focus there. Null at
        /// the first view.
        pub fn pop(self: *Self) ?usize {
            return if (self.len > 1) self.popTo(self.len - 2) else null;
        }

        /// Goes back to the view at `index`, the first being 0.
        pub fn popTo(self: *Self, index: usize) ?usize {
            if (index + 1 >= self.len) return null;
            self.len = index + 1;
            return self.focus[index];
        }

        /// Escape and Alt+Left go back. Returns what to focus then, and null
        /// for other keys and at the first view.
        pub fn handleKey(self: *Self, key: Key) ?usize {
            const back = (key.is(.escape) and !key.mods.alt) or (key.is(.left) and key.mods.alt);
            return if (back) self.pop() else null;
        }

        /// A left press on a title goes back to it, as `handleKey` does.
        pub fn handleMouse(self: *Self, event: MouseEvent, area: Rect) ?usize {
            return self.popTo(self.breadcrumbs().handleMouse(event, area) orelse return null);
        }

        fn breadcrumbs(self: *const Self) Breadcrumbs {
            var crumbs = self.crumbs;
            crumbs.items = self.titles[0..self.len];
            return crumbs;
        }

        /// What is left for the view itself.
        pub fn bodyArea(_: *const Self, area: Rect) Rect {
            const used = @min(area.height, 1);
            return .init(area.x, area.y + used, area.width, area.height - used);
        }

        /// Draws the titles, in the first row.
        pub fn render(self: Self, area: Rect, buf: *Buffer) void {
            self.breadcrumbs().render(area, buf);
        }
    };
}

test "views go back to what had the focus" {
    const testing = std.testing;
    const Screen = union(enum) { orders, order: u32 };
    var views: ViewStackOf(Screen) = .init(.orders, "Orders");
    try testing.expectEqual(null, views.handleKey(.{ .code = .escape }));
    views.push(.{ .order = 42 }, "42", 7);
    views.push(.{ .order = 43 }, "43", 2);
    try @import("../testing.zig").expectRender(testing.allocator, 30, 1, views, " <Orders>   <42>   <43>");
    try testing.expectEqual(2, views.handleKey(.{ .code = .escape }));
    try testing.expectEqual(42, views.current().order);
    try testing.expectEqual(7, views.handleMouse(.{ .col = 3, .row = 0, .button = .left, .action = .press }, .init(0, 0, 30, 5)));
    try testing.expect(views.current() == .orders);
    for (0..20) |i| views.push(.{ .order = @intCast(i) }, "x", i);
    try testing.expectEqual(19, views.current().order);
    try testing.expectEqual(14, views.pop());
}
