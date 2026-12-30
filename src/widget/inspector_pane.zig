//! `InspectorPane`: tabbed record-detail sidebar switching between structured
//! properties, raw payload lines, and recent events.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text_mod = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const InspectorTab = enum { properties, payload, events };

pub const InspectorField = struct {
    key: []const u8,
    value: []const u8,
};

pub const InspectorEvent = struct {
    time: []const u8 = "",
    message: []const u8,
    is_error: bool = false,
};

pub const InspectorPane = struct {
    title: []const u8 = "",
    tab: InspectorTab = .properties,
    properties: []const InspectorField = &.{},
    payload: []const u8 = "",
    events: []const InspectorEvent = &.{},
    selected: usize = 0,
    offset: usize = 0,
    empty_text: []const u8 = "Empty",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withFg(.cyan),
    tab_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn payloadLineCount(payload: []const u8) usize {
        if (payload.len == 0) return 0;
        return 1 + std.mem.count(u8, payload, "\n");
    }

    fn itemCount(self: InspectorPane) usize {
        return switch (self.tab) {
            .properties => self.properties.len,
            .payload => payloadLineCount(self.payload),
            .events => self.events.len,
        };
    }

    fn headerRows(self: InspectorPane, area: Rect) usize {
        if (area.height <= 1) return 0;
        if (self.title.len > 0 and area.height >= 3) return 2;
        return 1;
    }

    fn tabRowIndex(self: InspectorPane, area: Rect) ?usize {
        const h = self.headerRows(area);
        if (h == 0) return null;
        return h - 1;
    }

    fn bodyArea(self: InspectorPane, area: Rect) Rect {
        return rows.below(area, self.headerRows(area));
    }

    fn switchTab(self: *InspectorPane, next_tab: InspectorTab) void {
        if (self.tab != next_tab) {
            self.tab = next_tab;
            self.selected = 0;
            self.offset = 0;
        }
    }

    pub fn handleKey(self: *InspectorPane, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('1', .{})) {
            self.switchTab(.properties);
            return true;
        }
        if (key.matches('2', .{})) {
            self.switchTab(.payload);
            return true;
        }
        if (key.matches('3', .{})) {
            self.switchTab(.events);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.switchTab(switch (self.tab) {
                .properties => .events,
                .payload => .properties,
                .events => .payload,
            });
            return true;
        }
        if (key.is(.right) or key.is(.tab) or key.matches('l', .{})) {
            self.switchTab(switch (self.tab) {
                .properties => .payload,
                .payload => .events,
                .events => .properties,
            });
            return true;
        }
        return rows.handleKey(self, key, self.itemCount(), self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *InspectorPane, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (self.tabRowIndex(area)) |tr| {
            if (event.isLeft(.press) and event.row == area.y + @as(u16, @intCast(tr))) {
                const rel = event.col - area.x;
                const third = @max(@as(u16, 1), area.width / 3);
                if (rel < third) {
                    self.switchTab(.properties);
                } else if (rel < third *| 2) {
                    self.switchTab(.payload);
                } else {
                    self.switchTab(.events);
                }
                return true;
            }
        }
        return rows.handleMouse(self, event, self.bodyArea(area), self.itemCount()) != .none;
    }

    pub fn render(self: InspectorPane, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const hdr_n = self.headerRows(area);
        if (hdr_n == 2) {
            rows.cut(rows.rowRect(area, 0), self.title, self.title_style.over(self.style), buf);
        }
        if (self.tabRowIndex(area)) |tr| {
            var tab_row = rows.rowRect(area, tr);
            const tabs = [_]struct { id: InspectorTab, label: []const u8 }{
                .{ .id = .properties, .label = "Props" },
                .{ .id = .payload, .label = "Payload" },
                .{ .id = .events, .label = "Events" },
            };
            for (tabs) |t| {
                if (tab_row.isEmpty()) break;
                const active = self.tab == t.id;
                const st = if (active) self.tab_accent_style.over(self.style) else meta;
                if (active) {
                    tab_row = rows.leftFmt(tab_row, "[{s}] ", .{t.label}, st, buf);
                } else {
                    tab_row = rows.leftFmt(tab_row, " {s}  ", .{t.label}, st, buf);
                }
            }
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        const total = self.itemCount();
        if (total == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        switch (self.tab) {
            .properties => {
                const kw = @max(@as(u16, 4), rows.widest(self.properties, "key", @min(@as(u16, 16), body.width / 2)));
                var it = rows.visible(self, total, body);
                while (it.next()) |row| {
                    const prop = self.properties[row.index];
                    const cur = row.index == @min(self.selected, total - 1);
                    const base = rows.start(self, row.rect, cur, buf);
                    const rest = rows.column(row.rect, prop.key, @min(kw, row.rect.width), self.key_style.over(base), buf);
                    rows.cut(rest, prop.value, base, buf);
                }
            },
            .payload => {
                const v = rows.viewport(self, total, body.height);
                var lines = std.mem.splitScalar(u8, self.payload, '\n');
                var idx: usize = 0;
                var drawn: usize = 0;
                while (lines.next()) |line| : (idx += 1) {
                    if (idx < v.offset) continue;
                    if (drawn >= body.height) break;
                    const row_rect = rows.rowRect(body, drawn);
                    const cur = idx == @min(self.selected, total - 1);
                    const base = rows.start(self, row_rect, cur, buf);
                    const rest = rows.leftFmt(row_rect, "{d:>2} │ ", .{@min(idx + 1, 99)}, self.meta_style.over(base), buf);
                    rows.cut(rest, line, base, buf);
                    drawn += 1;
                }
            },
            .events => {
                var it = rows.visible(self, total, body);
                while (it.next()) |row| {
                    const ev = self.events[row.index];
                    const cur = row.index == @min(self.selected, total - 1);
                    const base = rows.start(self, row.rect, cur, buf);
                    const glyph: []const u8 = if (ev.is_error) "! " else "• ";
                    const gst = if (ev.is_error) self.error_danger_style.over(base) else self.tab_accent_style.over(base);
                    var rest = rows.left(row.rect, glyph, gst, buf);
                    if (ev.time.len > 0) {
                        const tw = @min(@as(u16, 10), text_mod.width(ev.time));
                        rest = rows.column(rest, ev.time, @min(tw, rest.width), self.meta_style.over(base), buf);
                    }
                    rows.cut(rest, ev.message, base, buf);
                }
            },
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "inspector pane renders tabs, properties, payload and events" {
    var pane: InspectorPane = .{
        .title = "order #408",
        .properties = &.{
            .{ .key = "table", .value = "7 (patio)" },
            .{ .key = "status", .value = "fired" },
        },
        .payload = "{\"id\":408,\n \"covers\":4}",
        .events = &.{
            .{ .time = "19:02", .message = "ticket printed" },
            .{ .time = "19:05", .message = "printer jam", .is_error = true },
        },
    };
    try expectRender(
        testing.allocator,
        30,
        4,
        pane,
        \\order #408
        \\[Props]  Payload   Events
        \\table  7 (patio)
        \\status fired
        ,
    );
    const area: Rect = .init(0, 0, 30, 4);
    try testing.expect(pane.handleKey(.{ .code = .right }, area));
    try testing.expectEqual(InspectorTab.payload, pane.tab);
    try expectRender(
        testing.allocator,
        30,
        4,
        pane,
        \\order #408
        \\ Props  [Payload]  Events
        \\ 1 │ {"id":408,
        \\ 2 │  "covers":4}
        ,
    );
    try testing.expect(pane.handleKey(.{ .code = .{ .char = '3' } }, area));
    try testing.expectEqual(InspectorTab.events, pane.tab);
    try expectRender(testing.allocator, 0, 0, pane, "");
    try expectRender(testing.allocator, 1, 1, InspectorPane{}, "E");
}
