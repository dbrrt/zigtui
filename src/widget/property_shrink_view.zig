//! `PropertyShrinkView`: property-test counterexample shrink trail stepping
//! from initial failing random input down to minimal reproducer.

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

pub const ShrinkStepOutcome = enum {
    failed_shrunk,
    passed_discarded,
    minimal_repro,
};

pub const ShrinkTrailStep = struct {
    step_no: u16,
    input_repr: []const u8,
    outcome: ShrinkStepOutcome = .failed_shrunk,
    complexity: u16 = 0,
};

pub const PropertyShrinkView = struct {
    property_name: []const u8 = "prop_invariant",
    seed: u64 = 0x9e3779b9,
    steps: []const ShrinkTrailStep = &.{},
    selected: usize = 0,
    replay_requested: ?usize = null,
    show_complexity: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No counterexample shrink steps",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    repro_danger_style: Style = Style.default.withFg(.red).withBold(),
    shrink_warning_style: Style = Style.default.withFg(.yellow),
    pass_muted_style: Style = Style.default.withDim(),
    seed_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn outcomeBadge(o: ShrinkStepOutcome) []const u8 {
        return switch (o) {
            .failed_shrunk => "[▼ SHRNK] ",
            .passed_discarded => "[· PASS]  ",
            .minimal_repro => "[! MIN]   ",
        };
    }

    pub fn takeReplay(self: *PropertyShrinkView) ?usize {
        const r = self.replay_requested;
        self.replay_requested = null;
        return r;
    }

    pub fn handleKey(self: *PropertyShrinkView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_complexity = !self.show_complexity;
            return true;
        }
        const n = self.steps.len;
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
            self.replay_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PropertyShrinkView, event: MouseEvent, area: Rect) bool {
        const n = self.steps.len;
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
            if (next == cur) self.replay_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PropertyShrinkView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.steps.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rep_st = self.repro_danger_style.over(self.style);
        const shr_st = self.shrink_warning_style.over(self.style);
        const pas_st = self.pass_muted_style.over(self.style);
        const sed_st = self.seed_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "seed:0x{x} · {d} steps", .{ self.seed, n }, sed_st, buf);
            rows.cut(hdr, self.property_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const st = self.steps[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const o_st = switch (st.outcome) {
                .minimal_repro => rep_st,
                .failed_shrunk => shr_st,
                .passed_discarded => pas_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_complexity) {
                rem = rows.rightFmt(rem, 4, " sz={d}", .{st.complexity}, meta, buf);
            }

            var nbuf: [12]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "#{d:<2} ", .{st.step_no}) catch "";
            rem = rows.left(rem, ntxt, meta, buf);
            rem = rows.left(rem, outcomeBadge(st.outcome), o_st, buf);

            rows.cut(
                rem,
                st.input_repr,
                if (is_sel) self.selected_style.over(self.style) else if (st.outcome == .minimal_repro) rep_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "property shrink view navigates shrink trail and replays minimal reproducer" {
    var ps: PropertyShrinkView = .{
        .property_name = "prop_brine_ratio",
        .seed = 0xcafe1234,
        .steps = &.{
            .{ .step_no = 0, .input_repr = "[8402, 0, 192, 44]", .outcome = .failed_shrunk, .complexity = 98 },
            .{ .step_no = 4, .input_repr = "[1, 0]", .outcome = .minimal_repro, .complexity = 2 },
        },
    };
    try testing.expect(ps.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ps.selected);
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), ps.takeReplay());
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!ps.show_complexity);
    try testing.expect(ps.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ps.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ps.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ps, "");
    try expectRender(testing.allocator, 1, 1, PropertyShrinkView{}, "N");
}
