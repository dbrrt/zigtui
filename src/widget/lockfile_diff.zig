//! `LockfileDiff`: dependency upgrade table classifying bumped, downgraded,
//! added, and removed packages with semver risk tags.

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

pub const LockChangeKind = enum {
    bumped,
    downgraded,
    added,
    removed,
};

pub const SemverRisk = enum {
    patch,
    minor,
    major,
    breaking,
};

pub const LockPackageDiff = struct {
    name: []const u8,
    old_ver: []const u8 = "",
    new_ver: []const u8 = "",
    kind: LockChangeKind = .bumped,
    risk: SemverRisk = .patch,
};

pub const LockfileDiff = struct {
    title: []const u8 = "Lockfile Diff",
    changes: []const LockPackageDiff = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_risk: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Lockfile clean",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    bump_info_style: Style = Style.default.withFg(.cyan).withBold(),
    down_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rem_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn majorRiskCount(self: LockfileDiff) usize {
        var count: usize = 0;
        for (self.changes) |ch| {
            if (ch.risk == .major or ch.risk == .breaking) count += 1;
        }
        return count;
    }

    pub fn takePin(self: *LockfileDiff) ?usize {
        const p = self.pin_requested;
        self.pin_requested = null;
        return p;
    }

    pub fn kindTag(k: LockChangeKind) []const u8 {
        return switch (k) {
            .bumped => "▲ BUMP",
            .downgraded => "▼ DOWN",
            .added => "+ ADD ",
            .removed => "- REM ",
        };
    }

    pub fn riskTag(r: SemverRisk) []const u8 {
        return switch (r) {
            .patch => "patch",
            .minor => "minor",
            .major => "MAJOR",
            .breaking => "BREAK",
        };
    }

    pub fn handleKey(self: *LockfileDiff, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_risk = !self.show_risk;
            return true;
        }
        const n = self.changes.len;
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
        if (key.is(.enter) or key.matches('p', .{})) {
            self.pin_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LockfileDiff, event: MouseEvent, area: Rect) bool {
        const n = self.changes.len;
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
            if (next == cur) self.pin_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LockfileDiff, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.changes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const add_st = self.add_success_style.over(self.style);
        const bmp_st = self.bump_info_style.over(self.style);
        const dwn_st = self.down_warning_style.over(self.style);
        const rem_st = self.rem_danger_style.over(self.style);

        const maj = self.majorRiskCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} pkgs ({d} major)",
                .{ n, maj },
                if (maj > 0) rem_st else add_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ch = self.changes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (ch.kind) {
                .bumped => bmp_st,
                .downgraded => dwn_st,
                .added => add_st,
                .removed => rem_st,
            };
            const r_st = switch (ch.risk) {
                .patch => add_st,
                .minor => bmp_st,
                .major => dwn_st,
                .breaking => rem_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_risk) {
                rem = rows.rightFmt(rem, 4, " [{s}]", .{riskTag(ch.risk)}, r_st, buf);
            }

            var kbuf: [14]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{kindTag(ch.kind)}) catch "";
            rem = rows.left(rem, ktxt, k_st, buf);

            rem = rows.left(
                rem,
                ch.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rem = rows.left(rem, " ", meta, buf);

            if (ch.old_ver.len > 0 and ch.new_ver.len > 0) {
                var vbuf: [40]u8 = undefined;
                const vtxt = std.fmt.bufPrint(&vbuf, "{s} -> {s}", .{ ch.old_ver, ch.new_ver }) catch "";
                rows.cut(rem, vtxt, meta, buf);
            } else if (ch.new_ver.len > 0) {
                rows.cut(rem, ch.new_ver, add_st, buf);
            } else if (ch.old_ver.len > 0) {
                rows.cut(rem, ch.old_ver, rem_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lockfile diff counts major semver upgrades and requests version pins" {
    var ld: LockfileDiff = .{
        .changes = &.{
            .{ .name = "saffron-tls", .old_ver = "1.2.4", .new_ver = "2.0.0", .kind = .bumped, .risk = .major },
            .{ .name = "pantry-toml", .old_ver = "0.4.1", .new_ver = "0.4.3", .kind = .bumped, .risk = .patch },
            .{ .name = "umami-json", .new_ver = "0.9.0", .kind = .added, .risk = .minor },
        },
    };
    try testing.expectEqual(@as(usize, 1), ld.majorRiskCount());
    try testing.expect(ld.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ld.selected);
    try testing.expect(ld.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), ld.takePin());
    try testing.expect(ld.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!ld.show_risk);
    try testing.expect(ld.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), ld.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ld.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ld, "");
    try expectRender(testing.allocator, 1, 1, LockfileDiff{}, "L");
}
