//! `Theme`: one set of named styles for a whole app.
//!
//! `apply` returns a copy of a widget with the theme filled in wherever the
//! widget still has the default for that field. A style you set yourself
//! stays:
//!
//! ```zig
//! const theme: zui.Theme = .dark;
//! theme.apply(zui.List{ .items = &items }).render(area, buf);
//! ```
//!
//! It goes by field name, so it works on your own widgets too.

const std = @import("std");
const style_mod = @import("style.zig");

const Color = style_mod.Color;
const Style = style_mod.Style;

pub const Theme = struct {
    /// Ordinary content.
    text: Style = .{},
    /// Placeholders, help and anything else secondary.
    muted: Style = Style.default.withDim(),
    /// Titles, headers and labels that lead the eye.
    title: Style = Style.default.withBold(),
    /// The filled part of a bar, a thumb, a checked mark.
    accent: Style = .{},
    /// The selected row, tab or button, and whatever has focus.
    selection: Style = Style.default.withReverse(),
    success: Style = Style.default.withFg(.green),
    warning: Style = Style.default.withFg(.yellow),
    danger: Style = Style.default.withFg(.red),
    /// Frames and rules.
    border: Style = .{},

    /// Attributes only, no colors.
    pub const plain: Theme = .{};

    pub const dark: Theme = .{
        .muted = Style.default.withFg(.bright_black),
        .title = Style.default.withFg(.bright_cyan).withBold(),
        .accent = Style.default.withFg(.cyan),
        .selection = Style.default.withFg(.black).withBg(.cyan),
        .border = Style.default.withFg(.bright_black),
    };

    pub const light: Theme = .{
        .muted = Style.default.withFg(.bright_black),
        .title = Style.default.withFg(.blue).withBold(),
        .accent = Style.default.withFg(.blue),
        .selection = Style.default.withFg(.bright_white).withBg(.blue),
        .border = Style.default.withFg(.bright_black),
    };

    /// For a dark screen, with bright colors only and nothing dimmed.
    pub const high_contrast: Theme = .{
        .text = Style.default.withFg(.bright_white),
        .muted = Style.default.withFg(.white),
        .title = Style.default.withFg(.bright_cyan).withBold(),
        .accent = Style.default.withFg(.bright_cyan),
        .selection = Style.default.withFg(.black).withBg(.bright_yellow).withBold(),
        .success = Style.default.withFg(.bright_green),
        .warning = Style.default.withFg(.bright_yellow).withBold(),
        .danger = Style.default.withFg(.rgbOf(255, 150, 150)).withBold(),
        .border = Style.default.withFg(.bright_white),
    };

    /// `widget` with every style it left at its default taken from here.
    pub fn apply(self: Theme, widget: anytype) @TypeOf(widget) {
        var themed = widget;
        inline for (@typeInfo(@TypeOf(widget)).@"struct".fields) |field| {
            if (field.type != Style) continue;
            const role = comptime roleOf(field.name) orelse continue;
            const default = comptime field.defaultValue() orelse continue;
            if (@field(widget, field.name).eql(default))
                @field(themed, field.name) = @field(self, @tagName(role));
        }
        return themed;
    }

    const Role = std.meta.FieldEnum(Theme);

    /// The theme's style for a widget's style field, by the end of its name.
    fn roleOf(comptime name: []const u8) ?Role {
        const roles = .{
            .{ Role.selection, .{ "selected_style", "selection_style", "match_style", "selected_button_style", "cursor_style", "active_style", "focused_style", "focused_thumb_style", "status_style" } },
            .{ Role.muted, .{ "placeholder_style", "help_style", "description_style", "suggestion_style", "unfilled_style", "arrow_style", "disabled_style", "off_style", "value_style", "guide_style", "badge_style", "gutter_style", "tick_style", "axis_style", "elapsed_style", "quote_style", "marker_style", "meta_style", "debug_style", "offset_style" } },
            .{ Role.title, .{ "title_style", "header_style", "heading_style", "footer_style", "key_style" } },
            .{ Role.accent, .{ "accent_style", "filled_style", "thumb_style", "bar_style", "checked_style", "icon_style", "primary_style", "code_style", "link_style", "hunk_style", "info_style" } },
            .{ Role.success, .{ "on_style", "success_style", "added_style" } },
            .{ Role.warning, .{"warning_style"} },
            .{ Role.danger, .{ "error_style", "required_style", "danger_style", "removed_style" } },
            .{ Role.border, .{"border_style"} },
            .{ Role.text, .{ "style", "label_style", "message_style", "button_style", "popup_style" } },
        };
        // Whole names first: `unfilled_style` also ends in `filled_style`.
        inline for (roles) |entry| {
            inline for (entry[1]) |field| {
                if (std.mem.eql(u8, name, field)) return entry[0];
            }
        }
        inline for (roles) |entry| {
            inline for (entry[1]) |field| {
                if (std.mem.endsWith(u8, name, "_" ++ field)) return entry[0];
            }
        }
        return null;
    }
};

const testing = std.testing;
const widget_mod = @import("widget/mod.zig");

test "defaults take the theme and explicit styles stay" {
    const mine = Style.default.withFg(.magenta);
    const list = Theme.dark.apply(widget_mod.List{ .items = &.{"a"}, .style = mine });
    try testing.expectEqual(mine, list.style);
    try testing.expectEqual(Theme.dark.selection, list.selected_style);
    try testing.expectEqual(1, list.items.len);

    const slider = Theme.dark.apply(widget_mod.Slider{});
    try testing.expectEqual(Theme.dark.accent, slider.filled_style);
    try testing.expectEqual(Theme.dark.muted, slider.unfilled_style);
    try testing.expectEqual(Theme.dark.selection, slider.focused_thumb_style);
}

test "a caller's own widget is themed by field name" {
    const Mine = struct { row_selected_style: Style = .{}, count: u8 = 3, odd: Style = .{} };
    const themed = Theme.light.apply(Mine{});
    try testing.expectEqual(Theme.light.selection, themed.row_selected_style);
    try testing.expectEqual(Style.default, themed.odd);
}

test "every style field of the built-in widgets has a role" {
    @setEvalBranchQuota(200_000);
    inline for (comptime std.meta.declarations(widget_mod)) |decl| {
        const T = @field(widget_mod, decl.name);
        if (@TypeOf(T) != type or @typeInfo(T) != .@"struct") continue;
        inline for (@typeInfo(T).@"struct".fields) |field| {
            if (field.type == Style and comptime Theme.roleOf(field.name) == null) {
                std.debug.print("{s}.{s} has no role in the theme\n", .{ decl.name, field.name });
                return error.StyleWithoutRole;
            }
        }
    }
}

test "the high contrast theme is easy to read" {
    const black: Color.Rgb = .{ .r = 0, .g = 0, .b = 0 };
    try testing.expectApproxEqAbs(21, Color.contrast(black, .{ .r = 255, .g = 255, .b = 255 }), 0.01);
    inline for (@typeInfo(Theme).@"struct".fields) |field| {
        const st: Style = @field(Theme.high_contrast, field.name);
        try testing.expect(Color.contrast(st.fg.toRgb().?, st.bg.toRgb() orelse black) >= 7);
        try testing.expect(!st.mods.dim);
    }
}
