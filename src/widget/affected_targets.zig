//! `AffectedTargets`: changed-files impact tree highlighting affected
//! monorepo libraries, binaries, and test suites to rebuild.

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

pub const AffectedTargetKind = enum {
    library,
    binary,
    test_suite,
};

pub const AffectedTargetNode = struct {
    name: []const u8,
    kind: AffectedTargetKind = .library,
    depth: u8 = 0,
    direct: bool = true,
    reason_file: []const u8 = "",
};

pub const AffectedTargets = struct {
    title: []const u8 = "Affected Targets",
    targets: []const AffectedTargetNode = &.{},
    selected: usize = 0,
    rebuild_requested: ?usize = null,
    show_reasons: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No targets affected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    direct_danger_style: Style = Style.default.withFg(.red).withBold(),
    trans_warning_style: Style = Style.default.withFg(.yellow),
    kind_info_style: Style = Style.default.withFg(.cyan),
    reason_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn directCount(self: AffectedTargets) usize {
        var count: usize = 0;
        for (self.targets) |t| {
            if (t.direct) count += 1;
        }
        return count;
    }

    pub fn takeRebuild(self: *AffectedTargets) ?usize {
        const r = self.rebuild_requested;
        self.rebuild_requested = null;
        return r;
    }

    pub fn kindTag(k: AffectedTargetKind) []const u8 {
        return switch (k) {
            .library => "lib ",
            .binary => "bin ",
            .test_suite => "test",
        };
    }

    pub fn handleKey(self: *AffectedTargets, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_reasons = !self.show_reasons;
            return true;
        }
        const n = self.targets.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.rebuild_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AffectedTargets, event: MouseEvent, area: Rect) bool {
        const n = self.targets.len;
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
            if (next == cur) self.rebuild_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: AffectedTargets, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.targets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const dir_st = self.direct_danger_style.over(self.style);
        const trn_st = self.trans_warning_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const rsn_st = self.reason_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} rebuild ({d} direct)",
                .{ n, self.directCount() },
                trn_st,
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
            const t = self.targets[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.right(
                rem,
                if (t.direct) " [direct]" else " [trans ]",
                4,
                if (t.direct) dir_st else trn_st,
                buf,
            );

            const d: u16 = @min(@as(u16, t.depth), 5);
            var step: u16 = 0;
            while (step < d and rem.width > 2) : (step += 1) {
                rem = rows.left(rem, if (step + 1 == d) "└─" else "  ", meta, buf);
            }

            var kbuf: [12]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{kindTag(t.kind)}) catch "";
            rem = rows.left(rem, ktxt, knd_st, buf);

            rem = rows.left(
                rem,
                t.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_reasons and t.reason_file.len > 0) {
                var fbuf: [40]u8 = undefined;
                const ftxt = std.fmt.bufPrint(&fbuf, " <- {s}", .{t.reason_file}) catch "";
                rows.cut(rem, ftxt, rsn_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "affected targets highlights direct vs transitive monorepo rebuilds" {
    var at: AffectedTargets = .{
        .targets = &.{
            .{ .name = "pantry-core", .kind = .library, .depth = 0, .direct = true, .reason_file = "stock.zig" },
            .{ .name = "bistro-cli", .kind = .binary, .depth = 1, .direct = false, .reason_file = "pantry-core" },
            .{ .name = "stock-tests", .kind = .test_suite, .depth = 1, .direct = true, .reason_file = "stock.zig" },
        },
    };
    try testing.expectEqual(@as(usize, 2), at.directCount());
    try testing.expect(at.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), at.selected);
    try testing.expect(at.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), at.takeRebuild());
    try testing.expect(at.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!at.show_reasons);
    try testing.expect(at.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), at.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    at.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, at, "");
    try expectRender(testing.allocator, 1, 1, AffectedTargets{}, "N");
}
