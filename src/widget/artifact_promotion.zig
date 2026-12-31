//! `ArtifactPromotion`: immutable digest pipeline (`build -> staging -> prod`)
//! showing SLSA provenance verification and manual approval gates.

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

pub const PromotionGateStatus = enum {
    promoted,
    awaiting_approval,
    blocked,
    queued,
};

pub const PromotionStageRow = struct {
    stage_name: []const u8,
    gate_status: PromotionGateStatus = .promoted,
    provenance_verified: bool = true,
    approver: []const u8 = "auto",
};

pub const ArtifactPromotion = struct {
    artifact_name: []const u8 = "oci://bistro/order-api",
    digest_short: []const u8 = "sha256:9f41c8",
    stages: []const PromotionStageRow = &.{},
    selected: usize = 0,
    approve_requested: ?usize = null,
    show_provenance: bool = true,
    show_approvers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No promotion stages configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    promoted_success_style: Style = Style.default.withFg(.green),
    await_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    blocked_danger_style: Style = Style.default.withFg(.red).withBold(),
    digest_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pendingGateCount(self: ArtifactPromotion) usize {
        var count: usize = 0;
        for (self.stages) |st| {
            if (st.gate_status == .awaiting_approval) count += 1;
        }
        return count;
    }

    pub fn takeApprove(self: *ArtifactPromotion) ?usize {
        const a = self.approve_requested;
        self.approve_requested = null;
        return a;
    }

    pub fn handleKey(self: *ArtifactPromotion, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_provenance = !self.show_provenance;
            return true;
        }
        if (key.matches('a', .{})) {
            self.show_approvers = !self.show_approvers;
            return true;
        }
        const n = self.stages.len;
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
        if (key.is(.enter)) {
            self.approve_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ArtifactPromotion, event: MouseEvent, area: Rect) bool {
        const n = self.stages.len;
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
            if (next == cur) self.approve_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ArtifactPromotion, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.stages.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const prm_st = self.promoted_success_style.over(self.style);
        const awt_st = self.await_warning_style.over(self.style);
        const blk_st = self.blocked_danger_style.over(self.style);
        const dig_st = self.digest_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, " {s}", .{self.digest_short}, dig_st, buf);
            rows.cut(hdr, self.artifact_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const st = self.stages[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const g_st = switch (st.gate_status) {
                .promoted => prm_st,
                .awaiting_approval => awt_st,
                .blocked => blk_st,
                .queued => meta,
            };
            const g_tag = switch (st.gate_status) {
                .promoted => "[✓LIVE]  ",
                .awaiting_approval => "[!GATE]  ",
                .blocked => "[✕BLOCK] ",
                .queued => "[·WAIT]  ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_approvers) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{st.approver}, meta, buf);
            }
            if (self.show_provenance) {
                rem = rows.right(
                    rem,
                    if (st.provenance_verified) " [✓SLSA]" else " [✕UNSIG]",
                    6,
                    if (st.provenance_verified) prm_st else blk_st,
                    buf,
                );
            }

            rem = rows.left(rem, g_tag, g_st, buf);
            rem = rows.left(rem, if (idx == 0) "● " else "└▸ ", dig_st, buf);
            rows.cut(
                rem,
                st.stage_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "artifact promotion counts pending approval gates and triggers stage approval" {
    var ap: ArtifactPromotion = .{
        .stages = &.{
            .{ .stage_name = "build-ci", .gate_status = .promoted, .provenance_verified = true, .approver = "sigstore" },
            .{ .stage_name = "eu-prod", .gate_status = .awaiting_approval, .provenance_verified = true, .approver = "kenji" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ap.pendingGateCount());
    try testing.expect(ap.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ap.selected);
    try testing.expect(ap.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ap.takeApprove());
    try testing.expect(ap.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!ap.show_provenance);
    try testing.expect(ap.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!ap.show_approvers);
    try testing.expect(ap.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ap.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ap.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ap, "");
    try expectRender(testing.allocator, 1, 1, ArtifactPromotion{}, "N");
}
