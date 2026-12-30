//! `Callout`: a titled note, tip, important, warning, or caution block with a
//! left accent rail and wrapped body text.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Content = rich.Content;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CalloutKind = enum {
    note,
    tip,
    important,
    warning,
    caution,

    pub fn icon(self: CalloutKind) []const u8 {
        return switch (self) {
            .note => "i",
            .tip => "★",
            .important => "◆",
            .warning => "▲",
            .caution => "✗",
        };
    }

    pub fn label(self: CalloutKind) []const u8 {
        return switch (self) {
            .note => "Note",
            .tip => "Tip",
            .important => "Important",
            .warning => "Warning",
            .caution => "Caution",
        };
    }

    pub fn color(self: CalloutKind) Color {
        return switch (self) {
            .note => .cyan,
            .tip => .green,
            .important => .magenta,
            .warning => .yellow,
            .caution => .red,
        };
    }
};

pub const Callout = struct {
    kind: CalloutKind = .note,
    title: []const u8 = "",
    body: Content = .{ .text = "" },
    show_rail: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    message_style: Style = .{},

    fn gutter(self: Callout) u16 {
        return if (self.show_rail) 2 else 0;
    }

    /// Rows needed to show the heading and wrapped body at `width`.
    pub fn height(self: Callout, width: u16) u16 {
        const inner_w = width -| self.gutter();
        if (inner_w == 0) return 1;
        const body_h = if (self.body.width() == 0) 0 else self.body.wrappedHeight(inner_w);
        return 1 +| body_h;
    }

    pub fn render(self: Callout, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const accent = Style.default.withFg(self.kind.color()).over(self.style);
        const heading_st = self.title_style.over(accent);
        const rail_w = self.gutter();

        if (self.show_rail) {
            var r: u16 = 0;
            while (r < area.height) : (r += 1) {
                _ = rows.left(rows.rowRect(area, r), "┃", accent, buf);
            }
        }

        const content_area = rows.skip(area, rail_w);
        if (content_area.isEmpty()) return;

        var head = rows.rowRect(content_area, 0);
        head = rows.left(head, self.kind.icon(), heading_st, buf);
        head = rows.skip(head, 1);
        const heading = if (self.title.len > 0) self.title else self.kind.label();
        rows.cut(head, heading, heading_st, buf);

        const body_area = rows.below(content_area, 1);
        if (!body_area.isEmpty() and self.body.width() > 0) {
            self.body.drawWrapped(body_area, buf, self.message_style.over(self.style), .left);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "callout renders rail, icon heading and wrapped body" {
    const callout: Callout = .{
        .kind = .warning,
        .title = "Shellfish station",
        .body = .{ .text = "Keep tongs separate from broth ladles." },
    };
    try testing.expectEqual(@as(u16, 3), callout.height(26));
    try expectRender(testing.allocator, 26, 3, callout,
        \\┃ ▲ Shellfish station
        \\┃ Keep tongs separate from
        \\┃ broth ladles.
    );
    try expectRender(testing.allocator, 0, 0, callout, "");
    try expectRender(testing.allocator, 1, 1, callout, "┃");
}
