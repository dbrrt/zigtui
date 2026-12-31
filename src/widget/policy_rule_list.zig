//! `PolicyRuleList`: input/output guardrail rules table displaying stage scope,
//! enforcement action, cumulative trigger counts, and enable toggle requests.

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

pub const PolicyAction = enum {
    block,
    redact,
    warn,
    audit,
};

pub const PolicyRule = struct {
    name: []const u8,
    stage: []const u8 = "input",
    action: PolicyAction = .block,
    triggers: u32 = 0,
    enabled: bool = true,
};

pub const PolicyRuleList = struct {
    title: []const u8 = "Guardrail Policy Rules",
    rules: []const PolicyRule = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No guardrail rules configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    off_muted_style: Style = Style.default.withDim(),
    block_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    stage_accent_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn enabledCount(self: PolicyRuleList) usize {
        var count: usize = 0;
        for (self.rules) |r| {
            if (r.enabled) count += 1;
        }
        return count;
    }

    pub fn totalTriggers(self: PolicyRuleList) u64 {
        var sum: u64 = 0;
        for (self.rules) |r| sum += r.triggers;
        return sum;
    }

    pub fn takeToggle(self: *PolicyRuleList) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn actionBadge(a: PolicyAction) []const u8 {
        return switch (a) {
            .block => "BLOCK ",
            .redact => "REDACT",
            .warn => "WARN  ",
            .audit => "AUDIT ",
        };
    }

    pub fn handleKey(self: *PolicyRuleList, key: Key) bool {
        const n = self.rules.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.matches(' ', .{}) or key.is(.enter)) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PolicyRuleList, event: MouseEvent, area: Rect) bool {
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
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PolicyRuleList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.rules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const on_st = self.on_success_style.over(self.style);
        const off_st = self.off_muted_style.over(self.style);
        const blk_st = self.block_danger_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);
        const stg_st = self.stage_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} active ({d} hits)",
                .{ self.enabledCount(), n, self.totalTriggers() },
                on_st,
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
            const rule = self.rules[idx];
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
            rem = rows.rightFmt(rem, 4, "{d:>4}x", .{rule.triggers}, meta, buf);
            rem = rows.rightFmt(
                rem,
                4,
                " {s} ",
                .{actionBadge(rule.action)},
                switch (rule.action) {
                    .block => blk_st,
                    .redact, .warn => warn_st,
                    .audit => meta,
                },
                buf,
            );

            rem = rows.left(
                rem,
                if (rule.enabled) "[✓ ON ] " else "[· OFF] ",
                if (rule.enabled) on_st else off_st,
                buf,
            );

            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s}: ", .{rule.stage}) catch "";
            rem = rows.left(rem, stxt, stg_st, buf);

            rows.cut(
                rem,
                rule.name,
                if (is_sel) self.selected_style.over(self.style) else if (!rule.enabled) off_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "policy rule list counts enabled rules and emits toggle requests" {
    var prl: PolicyRuleList = .{
        .title = "Guardrail Policies",
        .rules = &.{
            .{ .name = "raw_allergen_disclaimer", .stage = "output", .action = .block, .triggers = 18, .enabled = true },
            .{ .name = "guest_card_pan_scrub", .stage = "input", .action = .redact, .triggers = 43, .enabled = true },
            .{ .name = "competitor_price_quote", .stage = "output", .action = .audit, .triggers = 5, .enabled = false },
        },
    };
    try testing.expectEqual(@as(usize, 2), prl.enabledCount());
    try testing.expectEqual(@as(u64, 66), prl.totalTriggers());
    try testing.expect(prl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), prl.selected);
    try testing.expect(prl.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expectEqual(@as(?usize, 1), prl.takeToggle());
    try testing.expect(prl.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), prl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    prl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, prl, "");
    try expectRender(testing.allocator, 1, 1, PolicyRuleList{}, "N");
}
