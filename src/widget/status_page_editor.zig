//! `StatusPageEditor`: public status-page composer setting component
//! severities (`operational`..`major_outage`) and subscriber incident note.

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

pub const PublicComponentHealth = enum {
    operational,
    degraded_perf,
    partial_outage,
    major_outage,
};

pub const StatusComponentRow = struct {
    component_name: []const u8,
    subscriber_count: u32 = 0,
    severity: PublicComponentHealth = .operational,
};

pub const StatusPageEditor = struct {
    page_title: []const u8 = "Status Page Composer",
    subscriber_note: []const u8 = "Investigating elevated checkout latency.",
    components: []const StatusComponentRow = &.{},
    selected: usize = 0,
    publish_requested: bool = false,
    cycle_requested: ?usize = null,
    show_subscriber_note: bool = true,
    show_subscriber_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No public status components",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    degraded_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    outage_danger_style: Style = Style.default.withFg(.red).withBold(),
    note_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(s: PublicComponentHealth) []const u8 {
        return switch (s) {
            .operational => "[✓OPERAT] ",
            .degraded_perf => "[~DEGRAD] ",
            .partial_outage => "[!PARTIAL]",
            .major_outage => "[✕MAJOR]  ",
        };
    }

    pub fn impactedCount(self: StatusPageEditor) usize {
        var count: usize = 0;
        for (self.components) |cm| {
            if (cm.severity != .operational) count += 1;
        }
        return count;
    }

    pub fn takePublish(self: *StatusPageEditor) bool {
        const p = self.publish_requested;
        self.publish_requested = false;
        return p;
    }

    pub fn takeCycle(self: *StatusPageEditor) ?usize {
        const c = self.cycle_requested;
        self.cycle_requested = null;
        return c;
    }

    pub fn handleKey(self: *StatusPageEditor, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.show_subscriber_note = !self.show_subscriber_note;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_subscriber_counts = !self.show_subscriber_counts;
            return true;
        }
        if (key.matches('p', .{})) {
            self.publish_requested = true;
            return true;
        }
        const n = self.components.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.cycle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StatusPageEditor, event: MouseEvent, area: Rect) bool {
        const n = self.components.len;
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
            const has_note = self.show_subscriber_note and after_hdr.height > 1;
            const body = rows.below(after_hdr, @intFromBool(has_note));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.cycle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: StatusPageEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.components.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const deg_st = self.degraded_warning_style.over(self.style);
        const out_st = self.outage_danger_style.over(self.style);
        const not_st = self.note_info_style.over(self.style);
        const imp = self.impactedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} impacted [p:pub]",
                .{ imp, n },
                if (imp > 0) deg_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.page_title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_note = self.show_subscriber_note and after_hdr.height > 1;
        if (has_note) {
            var nr = rows.rowRect(after_hdr, 0);
            nr = rows.left(nr, "  [NOTE] ", not_st, buf);
            rows.cut(nr, self.subscriber_note, meta, buf);
        }

        const body = rows.below(after_hdr, @intFromBool(has_note));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cm = self.components[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (cm.severity) {
                .operational => ok_st,
                .degraded_perf => deg_st,
                .partial_outage, .major_outage => out_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_subscriber_counts) {
                rem = rows.rightFmt(rem, 6, " {d} subs", .{cm.subscriber_count}, meta, buf);
            }
            rem = rows.left(rem, severityBadge(cm.severity), s_st, buf);
            rem = rows.left(rem, " ", self.style, buf);
            rows.cut(
                rem,
                cm.component_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "status page editor counts impacted components and emits publish and cycle requests" {
    var sp: StatusPageEditor = .{
        .page_title = "Status: status.bistro.io",
        .subscriber_note = "Mitigating PG pool saturation.",
        .components = &.{
            .{ .component_name = "Table Ordering", .subscriber_count = 1420, .severity = .partial_outage },
            .{ .component_name = "Gift Cards", .subscriber_count = 610, .severity = .operational },
        },
    };
    try testing.expectEqual(@as(usize, 1), sp.impactedCount());
    try testing.expect(sp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sp.selected);
    try testing.expect(sp.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expectEqual(@as(?usize, 1), sp.takeCycle());
    try testing.expect(sp.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(sp.takePublish());
    try testing.expect(sp.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(!sp.show_subscriber_note);
    try testing.expect(sp.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!sp.show_subscriber_counts);
    try testing.expect(sp.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sp, "");
    try expectRender(testing.allocator, 1, 1, StatusPageEditor{}, "N");
}
