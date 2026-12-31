//! `ProofObligations`: formal verification assertions table (`precondition`,
//! `loop invariant`, `bounds`) with SMT solver verdict and runtime.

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

pub const SolverVerdict = enum {
    proven,
    counterexample,
    timeout,
};

pub const ProofObligationRow = struct {
    kind: []const u8,
    goal: []const u8,
    solver: []const u8 = "z3",
    verdict: SolverVerdict = .proven,
    solve_ms: u32 = 0,
};

pub const ProofObligations = struct {
    title: []const u8 = "Proof Obligations",
    obligations: []const ProofObligationRow = &.{},
    selected: usize = 0,
    prove_requested: ?usize = null,
    show_solver_times: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No proof obligations generated",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    proven_success_style: Style = Style.default.withFg(.green).withBold(),
    cex_danger_style: Style = Style.default.withFg(.red).withBold(),
    timeout_warning_style: Style = Style.default.withFg(.yellow),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: SolverVerdict) []const u8 {
        return switch (v) {
            .proven => "[✓ QED] ",
            .counterexample => "[✕ CEX] ",
            .timeout => "[~ T/O] ",
        };
    }

    pub fn provenCount(self: ProofObligations) usize {
        var count: usize = 0;
        for (self.obligations) |ob| {
            if (ob.verdict == .proven) count += 1;
        }
        return count;
    }

    pub fn takeProve(self: *ProofObligations) ?usize {
        const p = self.prove_requested;
        self.prove_requested = null;
        return p;
    }

    pub fn handleKey(self: *ProofObligations, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_solver_times = !self.show_solver_times;
            return true;
        }
        const n = self.obligations.len;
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
            self.prove_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ProofObligations, event: MouseEvent, area: Rect) bool {
        const n = self.obligations.len;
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
            if (next == cur) self.prove_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ProofObligations, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.obligations.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const qed_st = self.proven_success_style.over(self.style);
        const cex_st = self.cex_danger_style.over(self.style);
        const tmo_st = self.timeout_warning_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const qeds = self.provenCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} proven",
                .{ qeds, n },
                if (qeds == n) qed_st else cex_st,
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
            const ob = self.obligations[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const v_st = switch (ob.verdict) {
                .proven => qed_st,
                .counterexample => cex_st,
                .timeout => tmo_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_solver_times) {
                rem = rows.rightFmt(rem, 4, " {s}:{d}ms", .{ ob.solver, ob.solve_ms }, meta, buf);
            }

            rem = rows.left(rem, verdictBadge(ob.verdict), v_st, buf);
            var kbuf: [20]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{ob.kind}) catch ob.kind;
            rem = rows.left(rem, ktxt, knd_st, buf);

            rows.cut(
                rem,
                ob.goal,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "proof obligations counts QED goals and requests solver re-run" {
    var po: ProofObligations = .{
        .obligations = &.{
            .{ .kind = "bounds", .goal = "idx < batch.len", .solver = "z3", .verdict = .proven, .solve_ms = 12 },
            .{ .kind = "ovf", .goal = "ppm + delta <= 65535", .solver = "cvc5", .verdict = .counterexample, .solve_ms = 41 },
        },
    };
    try testing.expectEqual(@as(usize, 1), po.provenCount());
    try testing.expect(po.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), po.selected);
    try testing.expect(po.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(@as(?usize, 1), po.takeProve());
    try testing.expect(po.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!po.show_solver_times);
    try testing.expect(po.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), po.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    po.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, po, "");
    try expectRender(testing.allocator, 1, 1, ProofObligations{}, "N");
}
