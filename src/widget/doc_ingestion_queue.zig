//! `DocIngestionQueue`: corpus indexing pipeline table tracking `parse`,
//! `chunk`, `embed`, and `upsert` stages per document with retry requests.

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

pub const IngestionStage = enum {
    queued,
    parse,
    chunk,
    embed,
    upsert,
    done,
    failed,
};

pub const IngestionDoc = struct {
    name: []const u8,
    stage: IngestionStage = .queued,
    chunks: u16 = 0,
    progress_pct: u8 = 0,
};

pub const DocIngestionQueue = struct {
    title: []const u8 = "Ingestion Pipeline",
    docs: []const IngestionDoc = &.{},
    selected: usize = 0,
    retry_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No documents in ingestion queue",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_info_style: Style = Style.default.withFg(.cyan).withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    queued_muted_style: Style = Style.default.withDim(),
    stage_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn completedCount(self: DocIngestionQueue) usize {
        var count: usize = 0;
        for (self.docs) |d| {
            if (d.stage == .done) count += 1;
        }
        return count;
    }

    pub fn failedCount(self: DocIngestionQueue) usize {
        var count: usize = 0;
        for (self.docs) |d| {
            if (d.stage == .failed) count += 1;
        }
        return count;
    }

    pub fn takeRetry(self: *DocIngestionQueue) ?usize {
        const r = self.retry_requested;
        self.retry_requested = null;
        return r;
    }

    pub fn stageBadges(stage: IngestionStage) []const u8 {
        return switch (stage) {
            .queued => "[·P ·C ·E ·U]",
            .parse => "[●P ·C ·E ·U]",
            .chunk => "[✓P ●C ·E ·U]",
            .embed => "[✓P ✓C ●E ·U]",
            .upsert => "[✓P ✓C ✓E ●U]",
            .done => "[✓P ✓C ✓E ✓U]",
            .failed => "[✕ FAILED   ]",
        };
    }

    pub fn handleKey(self: *DocIngestionQueue, key: Key) bool {
        const n = self.docs.len;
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
        if (key.matches('r', .{}) or key.is(.enter)) {
            self.retry_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DocIngestionQueue, event: MouseEvent, area: Rect) bool {
        const n = self.docs.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: DocIngestionQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.docs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const done_n = self.completedCount();
        const fail_n = self.failedCount();
        const done_st = self.done_success_style.over(self.style);
        const fail_st = self.failed_danger_style.over(self.style);
        const act_st = self.active_info_style.over(self.style);
        const q_st = self.queued_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (fail_n > 0) {
                hdr = rows.rightFmt(hdr, 6, "{d}/{d} ok {d} err", .{ done_n, n, fail_n }, fail_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d}/{d} indexed", .{ done_n, n }, done_st, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const stg_st = self.stage_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const doc = self.docs[idx];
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
            const pct: u8 = @min(doc.progress_pct, 100);
            const badge_style = switch (doc.stage) {
                .done => done_st,
                .failed => fail_st,
                .queued => q_st,
                else => act_st,
            };

            rem = rows.rightFmt(rem, 4, "{d:>3}%", .{pct}, meta, buf);
            rem = rows.rightFmt(rem, 4, "{d:>3}ch ", .{doc.chunks}, stg_st, buf);
            rem = rows.rightFmt(rem, 4, "{s} ", .{stageBadges(doc.stage)}, badge_style, buf);

            rows.cut(
                rem,
                doc.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "doc ingestion queue tracks pipeline stages and emits retry requests" {
    var diq: DocIngestionQueue = .{
        .title = "Corpus Ingestion",
        .docs = &.{
            .{ .name = "escoffier_sauces.pdf", .stage = .done, .chunks = 148, .progress_pct = 100 },
            .{ .name = "sourdough_fermentation.md", .stage = .embed, .chunks = 64, .progress_pct = 72 },
            .{ .name = "cellar_inventory.csv", .stage = .failed, .chunks = 12, .progress_pct = 19 },
        },
    };
    try testing.expectEqual(@as(usize, 1), diq.completedCount());
    try testing.expectEqual(@as(usize, 1), diq.failedCount());
    try testing.expect(diq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), diq.selected);
    try testing.expect(diq.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), diq.takeRetry());
    try testing.expect(diq.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), diq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    diq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, diq, "");
    try expectRender(testing.allocator, 1, 1, DocIngestionQueue{}, "N");
}
