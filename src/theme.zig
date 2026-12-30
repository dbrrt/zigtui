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
const syntax_mod = @import("syntax.zig");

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

    pub const nord: Theme = .{
        .text = Style.default.withFg(.rgbOf(216, 222, 233)),
        .muted = Style.default.withFg(.rgbOf(97, 110, 136)),
        .title = Style.default.withFg(.rgbOf(136, 192, 208)).withBold(),
        .accent = Style.default.withFg(.rgbOf(129, 161, 193)),
        .selection = Style.default.withFg(.rgbOf(46, 52, 64)).withBg(.rgbOf(136, 192, 208)),
        .success = Style.default.withFg(.rgbOf(163, 190, 140)),
        .warning = Style.default.withFg(.rgbOf(235, 203, 139)),
        .danger = Style.default.withFg(.rgbOf(191, 97, 106)),
        .border = Style.default.withFg(.rgbOf(76, 86, 106)),
    };

    pub const gruvbox: Theme = .{
        .text = Style.default.withFg(.rgbOf(235, 219, 178)),
        .muted = Style.default.withFg(.rgbOf(146, 131, 116)),
        .title = Style.default.withFg(.rgbOf(250, 189, 47)).withBold(),
        .accent = Style.default.withFg(.rgbOf(131, 165, 152)),
        .selection = Style.default.withFg(.rgbOf(40, 40, 40)).withBg(.rgbOf(250, 189, 47)),
        .success = Style.default.withFg(.rgbOf(184, 187, 38)),
        .warning = Style.default.withFg(.rgbOf(254, 128, 25)),
        .danger = Style.default.withFg(.rgbOf(251, 73, 52)),
        .border = Style.default.withFg(.rgbOf(102, 92, 84)),
    };

    pub const solarized_dark: Theme = .{
        .text = Style.default.withFg(.rgbOf(131, 148, 150)),
        .muted = Style.default.withFg(.rgbOf(88, 110, 117)),
        .title = Style.default.withFg(.rgbOf(42, 161, 152)).withBold(),
        .accent = Style.default.withFg(.rgbOf(38, 139, 210)),
        .selection = Style.default.withFg(.rgbOf(0, 43, 54)).withBg(.rgbOf(42, 161, 152)),
        .success = Style.default.withFg(.rgbOf(133, 153, 0)),
        .warning = Style.default.withFg(.rgbOf(181, 137, 0)),
        .danger = Style.default.withFg(.rgbOf(220, 50, 47)),
        .border = Style.default.withFg(.rgbOf(88, 110, 117)),
    };

    pub const solarized_light: Theme = .{
        .text = Style.default.withFg(.rgbOf(101, 123, 131)),
        .muted = Style.default.withFg(.rgbOf(147, 161, 161)),
        .title = Style.default.withFg(.rgbOf(38, 139, 210)).withBold(),
        .accent = Style.default.withFg(.rgbOf(42, 161, 152)),
        .selection = Style.default.withFg(.rgbOf(253, 246, 227)).withBg(.rgbOf(38, 139, 210)),
        .success = Style.default.withFg(.rgbOf(133, 153, 0)),
        .warning = Style.default.withFg(.rgbOf(181, 137, 0)),
        .danger = Style.default.withFg(.rgbOf(220, 50, 47)),
        .border = Style.default.withFg(.rgbOf(147, 161, 161)),
    };

    pub const catppuccin: Theme = .{
        .text = Style.default.withFg(.rgbOf(205, 214, 244)),
        .muted = Style.default.withFg(.rgbOf(108, 112, 134)),
        .title = Style.default.withFg(.rgbOf(203, 166, 247)).withBold(),
        .accent = Style.default.withFg(.rgbOf(137, 180, 250)),
        .selection = Style.default.withFg(.rgbOf(30, 30, 46)).withBg(.rgbOf(137, 180, 250)),
        .success = Style.default.withFg(.rgbOf(166, 227, 161)),
        .warning = Style.default.withFg(.rgbOf(249, 226, 175)),
        .danger = Style.default.withFg(.rgbOf(243, 139, 168)),
        .border = Style.default.withFg(.rgbOf(88, 91, 112)),
    };

    pub const dracula: Theme = .{
        .text = Style.default.withFg(.rgbOf(248, 248, 242)),
        .muted = Style.default.withFg(.rgbOf(98, 114, 164)),
        .title = Style.default.withFg(.rgbOf(189, 147, 249)).withBold(),
        .accent = Style.default.withFg(.rgbOf(139, 233, 253)),
        .selection = Style.default.withFg(.rgbOf(40, 42, 54)).withBg(.rgbOf(189, 147, 249)),
        .success = Style.default.withFg(.rgbOf(80, 250, 123)),
        .warning = Style.default.withFg(.rgbOf(241, 250, 140)),
        .danger = Style.default.withFg(.rgbOf(255, 85, 85)),
        .border = Style.default.withFg(.rgbOf(98, 114, 164)),
    };

    pub const tokyo_night: Theme = .{
        .text = Style.default.withFg(.rgbOf(192, 202, 245)),
        .muted = Style.default.withFg(.rgbOf(86, 95, 137)),
        .title = Style.default.withFg(.rgbOf(122, 162, 247)).withBold(),
        .accent = Style.default.withFg(.rgbOf(125, 207, 255)),
        .selection = Style.default.withFg(.rgbOf(26, 27, 38)).withBg(.rgbOf(122, 162, 247)),
        .success = Style.default.withFg(.rgbOf(158, 206, 106)),
        .warning = Style.default.withFg(.rgbOf(224, 175, 104)),
        .danger = Style.default.withFg(.rgbOf(247, 118, 142)),
        .border = Style.default.withFg(.rgbOf(65, 72, 104)),
    };

    pub const names = [_][]const u8{
        "plain",
        "dark",
        "light",
        "high_contrast",
        "nord",
        "gruvbox",
        "solarized_dark",
        "solarized_light",
        "catppuccin",
        "dracula",
        "tokyo_night",
    };

    /// Looks up a built-in theme by name, ignoring case.
    pub fn named(name: []const u8) ?Theme {
        inline for (names) |preset| {
            if (std.ascii.eqlIgnoreCase(name, preset)) return @field(Theme, preset);
        }
        return null;
    }

    /// Syntax highlighting colors derived from this theme's palette.
    pub fn syntaxColors(self: Theme) syntax_mod.Colors {
        var title_plain = self.title;
        title_plain.mods.bold = false;
        return .{
            .plain = self.text,
            .keyword = self.accent,
            .type = self.warning,
            .builtin = title_plain,
            .function = self.title,
            .string = self.success,
            .number = self.accent,
            .comment = self.muted,
            .key = title_plain,
            .punctuation = self.muted,
        };
    }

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

test "named palettes and matching syntax colors" {
    for (Theme.names) |name| {
        const preset = Theme.named(name).?;
        const syn = preset.syntaxColors();
        try testing.expectEqual(preset.accent, syn.keyword);
        try testing.expectEqual(preset.success, syn.string);
        try testing.expectEqual(preset.muted, syn.comment);
    }
    try testing.expectEqual(Theme.nord, Theme.named("NORD").?);
    try testing.expectEqual(null, Theme.named("unknown"));
}
