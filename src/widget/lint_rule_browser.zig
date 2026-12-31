//! `LintRuleBrowser`: searchable linter rules catalog displaying rule ID,
//! category, severity selector, and side-by-side fail/pass snippet examples.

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

pub const LintSeverity = enum {
    off,
    hint,
    warn,
    deny,
};

pub const LintRuleEntry = struct {
    id: []const u8,
    category: []const u8 = "style",
    severity: LintSeverity = .warn,
    summary: []const u8 = "",
    bad_example: []const u8 = "",
    good_example: []const u8 = "",
};

pub const LintRuleBrowser = struct {
    title: []const u8 = "Lint Rules",
    query: []const u8 = "",
    rules: []const LintRuleEntry = &.{},
    selected: usize = 0,
    cycle_severity_requested: ?usize = null,
    show_examples: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lint rules configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    hint_info_style: Style = Style.default.withFg(.cyan),
    good_success_style: Style = Style.default.withFg(.green),
    cat_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeCount(self: LintRuleBrowser) usize {
        var count: usize = 0;
        for (self.rules) |rl| {
            if (rl.severity != .off) count += 1;
        }
        return count;
    }

    pub fn takeCycleSeverity(self: *LintRuleBrowser) ?usize {
        const c = self.cycle_severity_requested;
        self.cycle_severity_requested = null;
        return c;
    }

    pub fn severityBadge(s: LintSeverity) []const u8 {
        return switch (s) {
            .off => "OFF ",
            .hint => "HINT",
            .warn => "WARN",
            .deny => "DENY",
        };
    }

    pub fn handleKey(self: *LintRuleBrowser, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.show_examples = !self.show_examples;
            return true;
        }
        const n = self.rules.len;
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
        if (key.is(.enter) or key.matches('s', .{}) or key.matches(' ', .{})) {
            self.cycle_severity_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LintRuleBrowser, event: MouseEvent, area: Rect) bool {
        const n = self.rules.len;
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
            const after_hdr = rows.below(area, @intFromBool(has_hdr));
            const has_ex = self.show_examples and after_hdr.height > 1;
            const list_h: u16 = if (has_ex) after_hdr.height - 1 else after_hdr.height;
            const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.cycle_severity_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LintRuleBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.rules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const dny_st = self.deny_danger_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const hnt_st = self.hint_info_style.over(self.style);
        const gd_st = self.good_success_style.over(self.style);
        const cat_st = self.cat_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} active",
                .{ self.activeCount(), n },
                gd_st,
                buf,
            );
            hdr = rows.left(hdr, self.title, self.header_style.over(self.style), buf);
            if (self.query.len > 0) {
                var qbuf: [32]u8 = undefined;
                const qtxt = std.fmt.bufPrint(&qbuf, " /{s}/", .{self.query}) catch "";
                rows.cut(hdr, qtxt, hnt_st, buf);
            }
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_ex = self.show_examples and after_hdr.height > 1;
        const list_h: u16 = if (has_ex) after_hdr.height - 1 else after_hdr.height;
        const body: Rect = .init(after_hdr.x, after_hdr.y, after_hdr.width, list_h);

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rl = self.rules[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (rl.severity) {
                .off => meta,
                .hint => hnt_st,
                .warn => wrn_st,
                .deny => dny_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            var sbuf: [12]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "[{s}] ", .{severityBadge(rl.severity)}) catch "";
            rem = rows.left(rem, stxt, s_st, buf);

            var ibuf: [32]u8 = undefined;
            const itxt = std.fmt.bufPrint(&ibuf, "{s} ", .{rl.id}) catch rl.id;
            rem = rows.left(
                rem,
                itxt,
                if (is_sel) self.selected_style.over(self.style) else self.header_style.over(self.style),
                buf,
            );

            var cbuf: [20]u8 = undefined;
            const ctxt = std.fmt.bufPrint(&cbuf, "({s}) ", .{rl.category}) catch "";
            rem = rows.left(rem, ctxt, cat_st, buf);

            rows.cut(rem, rl.summary, self.label_style.over(self.style), buf);
        }

        if (has_ex) {
            const cur_rl = self.rules[sel];
            const ey = after_hdr.y + list_h;
            const half: u16 = after_hdr.width / 2;
            if (half > 3) {
                var bad_r: Rect = .init(after_hdr.x, ey, half, 1);
                bad_r = rows.left(bad_r, "✕ ", dny_st, buf);
                rows.cut(bad_r, cur_rl.bad_example, dny_st, buf);

                const rw: u16 = after_hdr.width - half;
                var gd_r: Rect = .init(after_hdr.x + half, ey, rw, 1);
                gd_r = rows.left(gd_r, " │ ✓ ", gd_st, buf);
                rows.cut(gd_r, cur_rl.good_example, gd_st, buf);
            } else {
                rows.cut(.init(after_hdr.x, ey, after_hdr.width, 1), cur_rl.good_example, gd_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lint rule browser counts active rules and cycles rule severity" {
    var lb: LintRuleBrowser = .{
        .query = "clamp",
        .rules = &.{
            .{
                .id = "Z014",
                .category = "compat",
                .severity = .deny,
                .summary = "use std.math.clamp",
                .bad_example = "@clamp(t, 0, 100)",
                .good_example = "std.math.clamp(t, 0, 100)",
            },
            .{
                .id = "S008",
                .category = "naming",
                .severity = .warn,
                .summary = "avoid shadowing int types",
                .bad_example = "const i0 = 0;",
                .good_example = "const idx = 0;",
            },
            .{
                .id = "F003",
                .category = "style",
                .severity = .off,
                .summary = "trailing comma",
                .bad_example = ".{ .a = 1 }",
                .good_example = ".{ .a = 1, }",
            },
        },
    };
    try testing.expectEqual(@as(usize, 2), lb.activeCount());
    try testing.expect(lb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lb.selected);
    try testing.expect(lb.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), lb.takeCycleSeverity());
    try testing.expect(lb.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!lb.show_examples);
    try testing.expect(lb.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), lb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    lb.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, lb, "");
    try expectRender(testing.allocator, 1, 1, LintRuleBrowser{}, "N");
}
