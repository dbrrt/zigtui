//! `ConfigDiffCard`: live ConfigMap or environment revision diff highlighting
//! keys modified, added, or removed since the last workload restart.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ConfigKeyChange = enum {
    modified,
    added,
    removed,
    unchanged,
};

pub const ConfigDiffEntry = struct {
    key: []const u8,
    running_val: []const u8 = "",
    live_val: []const u8 = "",
    change: ConfigKeyChange = .modified,
};

pub const ConfigDiffCard = struct {
    config_name: []const u8 = "ConfigMap: app-env",
    revision_label: []const u8 = "rev 14->15",
    entries: []const ConfigDiffEntry = &.{},
    selected: usize = 0,
    restart_requested: bool = false,
    show_old_values: bool = true,
    show_revision: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ConfigMap keys",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    removed_danger_style: Style = Style.default.withFg(.red).withBold(),
    modified_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rev_info_style: Style = Style.default.withFg(.cyan),
    unchanged_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn changePrefix(c: ConfigKeyChange) []const u8 {
        return switch (c) {
            .modified => "[~] ",
            .added => "[+] ",
            .removed => "[-] ",
            .unchanged => "[=] ",
        };
    }

    pub fn driftedKeyCount(self: ConfigDiffCard) usize {
        var count: usize = 0;
        for (self.entries) |en| {
            if (en.change != .unchanged) count += 1;
        }
        return count;
    }

    pub fn takeRestart(self: *ConfigDiffCard) bool {
        const r = self.restart_requested;
        self.restart_requested = false;
        return r;
    }

    pub fn handleKey(self: *ConfigDiffCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_old_values = !self.show_old_values;
            return true;
        }
        if (key.matches('v', .{})) {
            self.show_revision = !self.show_revision;
            return true;
        }
        if (key.is(.enter) or key.matches('r', .{})) {
            self.restart_requested = true;
            return true;
        }
        const n = self.entries.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ConfigDiffCard, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.restart_requested = true;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ConfigDiffCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const add_st = self.added_success_style.over(self.style);
        const rem_st = self.removed_danger_style.over(self.style);
        const mod_st = self.modified_warning_style.over(self.style);
        const rev_st = self.rev_info_style.over(self.style);
        const unc_st = self.unchanged_muted_style.over(self.style);
        const drift = self.driftedKeyCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                " {d} changed",
                .{drift},
                if (drift > 0) mod_st else add_st,
                buf,
            );
            if (self.show_revision) {
                hdr = rows.rightFmt(hdr, 6, " [{s}]", .{self.revision_label}, rev_st, buf);
            }
            rows.cut(hdr, self.config_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const en = self.entries[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const c_st = switch (en.change) {
                .modified => mod_st,
                .added => add_st,
                .removed => rem_st,
                .unchanged => unc_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.left(rem, changePrefix(en.change), c_st, buf);
            rem = rows.left(
                rem,
                en.key,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rem = rows.left(rem, ": ", meta, buf);

            var vbuf: [56]u8 = undefined;
            const vtxt = if (self.show_old_values and en.change == .modified)
                std.fmt.bufPrint(&vbuf, "{s} -> {s}", .{ en.running_val, en.live_val }) catch en.live_val
            else if (en.change == .removed)
                en.running_val
            else
                en.live_val;

            rows.cut(rem, vtxt, c_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "config diff card counts drifted keys and toggles old value preview" {
    var cd: ConfigDiffCard = .{
        .config_name = "ConfigMap: oven-env",
        .revision_label = "rev 8->9",
        .entries = &.{
            .{ .key = "MAX_TEMP_C", .running_val = "240", .live_val = "265", .change = .modified },
            .{ .key = "STEAM_BURST", .live_val = "true", .change = .added },
            .{ .key = "LOG_FMT", .running_val = "json", .live_val = "json", .change = .unchanged },
        },
    };
    try testing.expectEqual(@as(usize, 2), cd.driftedKeyCount());
    try testing.expect(cd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cd.selected);
    try testing.expect(cd.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(cd.takeRestart());
    try testing.expect(cd.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!cd.show_old_values);
    try testing.expect(cd.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!cd.show_revision);
    try testing.expect(cd.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cd.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cd.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cd, "");
    try expectRender(testing.allocator, 1, 1, ConfigDiffCard{}, "N");
}
