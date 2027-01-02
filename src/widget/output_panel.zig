//! `OutputPanel`: VS Code-style bottom workbench panel with Problems, Output,
//! Debug Console, and Terminal tabs, channel badge, severity-styled output
//! lines, and maximize/clear/close controls. Call `contentArea` to host custom
//! widgets (such as `DiagnosticsList` or `TerminalPane`) inside other tabs.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const OutputPanelTab = struct {
    title: []const u8,
    badge: u32 = 0,
};

pub const OutputSeverity = enum {
    trace,
    info,
    warning,
    err,
};

pub const OutputLine = struct {
    timestamp: []const u8 = "",
    source: []const u8 = "",
    message: []const u8,
    severity: OutputSeverity = .info,
};

pub const OutputPanelAction = enum {
    switch_tab,
    clear,
    toggle_maximize,
    close,
};

pub const OutputPanel = struct {
    tabs: []const OutputPanelTab = &.{},
    active_tab: usize = 0,
    /// Optional channel label shown on the right of the header (e.g. "Build", "zls").
    channel: []const u8 = "",
    lines: []const OutputLine = &.{},
    selected: usize = 0,
    offset: usize = 0,
    follow_tail: bool = true,
    maximized: bool = false,
    show_timestamps: bool = true,
    show_sources: bool = true,
    action: ?OutputPanelAction = null,
    empty_text: []const u8 = "No output",
    focused: bool = true,
    style: Style = .{},
    tab_active_style: Style = Style.default.withFg(.cyan).withBold().withUnderline(),
    tab_inactive_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.yellow).withBold(),
    border_style: Style = Style.default.withDim(),
    channel_style: Style = Style.default.withFg(.magenta),
    trace_style: Style = Style.default.withDim(),
    info_style: Style = .{},
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red).withBold(),
    selected_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the pending panel action, once.
    pub fn takeAction(self: *OutputPanel) ?OutputPanelAction {
        return rows.take(&self.action);
    }

    /// Inner body area below the panel tab bar and divider, for hosting
    /// external tab content (such as `DiagnosticsList` or `TerminalPane`).
    pub fn contentArea(self: OutputPanel, area: Rect) Rect {
        _ = self;
        if (area.height <= 1) return .init(area.x, area.y, area.width, 0);
        const header_h: u16 = if (area.height >= 3) 2 else 1;
        return rows.below(area, header_h);
    }

    /// Count of lines with `.err` severity.
    pub fn errorCount(self: OutputPanel) usize {
        var n: usize = 0;
        for (self.lines) |l| if (l.severity == .err) {
            n += 1;
        };
        return n;
    }

    const TabSpan = struct {
        index: usize,
        x: u16,
        width: u16,
    };

    fn computeTabs(self: OutputPanel, area: Rect, right_limit: u16, out: *[16]TabSpan) []const TabSpan {
        if (area.isEmpty() or self.tabs.len == 0) return out[0..0];
        var x = area.x;
        var n: usize = 0;
        const cap = @min(self.tabs.len, out.len);
        for (self.tabs[0..cap], 0..) |tab, i| {
            var bbuf: [16]u8 = undefined;
            const badge = if (tab.badge > 0) std.fmt.bufPrint(&bbuf, " ({d})", .{tab.badge}) catch "" else "";
            const w = text.width(tab.title) +| text.width(badge);
            if (x >= right_limit) break;
            const fit = @min(w, right_limit - x);
            if (fit == 0) break;
            out[n] = .{ .index = i, .x = x, .width = fit };
            n += 1;
            x +|= fit +| 2;
        }
        return out[0..n];
    }

    fn controlsWidth(area: Rect) u16 {
        return if (area.width >= 10) 6 else 0;
    }

    pub fn handleKey(self: *OutputPanel, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.escape)) {
            self.action = .close;
            return true;
        }
        if (key.is(.tab) and self.tabs.len > 0) {
            const cur = @min(self.active_tab, self.tabs.len - 1);
            if (key.mods.shift) {
                self.active_tab = if (cur == 0) self.tabs.len - 1 else cur - 1;
            } else {
                self.active_tab = (cur + 1) % self.tabs.len;
            }
            self.action = .switch_tab;
            return true;
        }
        if (key.code == .char and !key.mods.ctrl and !key.mods.alt) {
            const c = key.code.char;
            if (c >= '1' and c <= '9') {
                const idx: usize = @intCast(c - '1');
                if (idx < self.tabs.len) {
                    self.active_tab = idx;
                    self.action = .switch_tab;
                    return true;
                }
            }
        }
        if (key.matches('c', .{})) {
            self.action = .clear;
            return true;
        }
        if (key.matches('m', .{})) {
            self.maximized = !self.maximized;
            self.action = .toggle_maximize;
            return true;
        }
        if (key.matches('f', .{})) {
            self.follow_tail = !self.follow_tail;
            return true;
        }

        const n = self.lines.len;
        if (n == 0) return false;
        const body = self.contentArea(area);
        const cur = @min(self.selected, n - 1);
        if (key.matches('k', .{})) {
            self.follow_tail = false;
            self.selected = cur -| 1;
            self.offset = rows.viewport(self, n, body.height).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            self.follow_tail = (self.selected +| 1 == n);
            self.offset = rows.viewport(self, n, body.height).reveal(self.selected);
            return true;
        }
        if (rows.handleKey(self, key, n, body.height)) {
            self.follow_tail = (self.selected +| 1 >= n);
            return true;
        }
        return false;
    }

    /// Whether `pos` lies on a clickable tab or header control (`[□]` / `[×]`).
    pub fn headerControlAt(self: OutputPanel, pos: geometry.Position, area: Rect) bool {
        if (area.isEmpty() or !area.contains(pos) or pos.y != area.y) return false;
        const cw = controlsWidth(area);
        if (cw > 0 and pos.x >= area.right() - cw) return true;
        var spans: [16]TabSpan = undefined;
        for (self.computeTabs(area, area.right() - cw, &spans)) |sp| {
            if (pos.x >= sp.x and pos.x < sp.x + sp.width) return true;
        }
        return false;
    }

    pub fn handleMouse(self: *OutputPanel, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.row == area.y and event.isLeft(.press)) {
            const cw = controlsWidth(area);
            if (cw > 0 and event.col >= area.right() - cw) {
                const rel = event.col - (area.right() - cw);
                if (rel < 3) {
                    self.maximized = !self.maximized;
                    self.action = .toggle_maximize;
                } else {
                    self.action = .close;
                }
                return true;
            }
            var spans: [16]TabSpan = undefined;
            const placed = self.computeTabs(area, area.right() - cw, &spans);
            for (placed) |sp| {
                if (event.col >= sp.x and event.col < sp.x + sp.width) {
                    self.active_tab = sp.index;
                    self.action = .switch_tab;
                    return true;
                }
            }
            return false;
        }

        const body = self.contentArea(area);
        if (self.lines.len == 0 or body.isEmpty()) return false;
        const hit = rows.handleMouse(self, event, body, self.lines.len);
        if (hit != .none) {
            self.follow_tail = (self.selected +| 1 >= self.lines.len);
            return true;
        }
        return false;
    }

    fn severityStyle(self: OutputPanel, sev: OutputSeverity) Style {
        return switch (sev) {
            .trace => self.trace_style,
            .info => self.info_style,
            .warning => self.warning_style,
            .err => self.error_style,
        };
    }

    pub fn render(self: OutputPanel, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        // Header tab bar.
        var hdr = rows.rowRect(area, 0);
        const cw = controlsWidth(area);
        if (cw > 0) {
            const ctrl = if (self.maximized) "[▼][×]" else "[▲][×]";
            _ = buf.setString(area.right() - cw, area.y, ctrl, cw, meta);
            hdr.width -|= cw +| 1;
        }
        if (self.channel.len > 0 and hdr.width > 12) {
            hdr = rows.rightFmt(hdr, 8, "[{s}]", .{self.channel}, self.channel_style.over(self.style), buf);
        }

        if (self.tabs.len > 0) {
            const act = @min(self.active_tab, self.tabs.len - 1);
            var spans: [16]TabSpan = undefined;
            const placed = self.computeTabs(hdr, hdr.right(), &spans);
            for (placed) |sp| {
                const tab = self.tabs[sp.index];
                const is_act = (sp.index == act);
                const t_st = if (is_act) self.tab_active_style.over(self.style) else self.tab_inactive_style.over(self.style);
                var tab_rect = Rect.init(sp.x, area.y, sp.width, 1);
                tab_rect = rows.left(tab_rect, tab.title, t_st, buf);
                if (tab.badge > 0 and !tab_rect.isEmpty()) {
                    _ = rows.leftFmt(tab_rect, " ({d})", .{tab.badge}, self.badge_style.over(self.style), buf);
                }
            }
        }

        if (area.height >= 3) {
            buf.fill(rows.rowRect(area, 1), "─", self.border_style.over(self.style));
        }

        const body = self.contentArea(area);
        if (body.isEmpty()) return;

        if (self.lines.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.lines.len - 1);
        var copy = self;
        if (self.follow_tail and self.lines.len > body.height) {
            copy.offset = self.lines.len - body.height;
        }
        var vis = rows.visible(&copy, self.lines.len, body);
        while (vis.next()) |r| {
            const line = self.lines[r.index];
            const is_sel = (r.index == sel and !self.follow_tail);
            const base = rows.start(&self, r.rect, is_sel, buf);
            var rem = r.rect;

            if (self.show_timestamps and line.timestamp.len > 0 and rem.width > 12) {
                rem = rows.left(rem, line.timestamp, self.meta_style.over(base), buf);
                rem = rows.left(rem, " ", base, buf);
            }
            if (self.show_sources and line.source.len > 0 and rem.width > 10) {
                rem = rows.leftFmt(rem, "[{s}] ", .{line.source}, self.channel_style.over(base), buf);
            }
            const msg_st = if (is_sel and self.focused) base else self.severityStyle(line.severity).over(base);
            rows.cut(rem, line.message, msg_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "output panel switches tabs, counts errors, and toggles maximize" {
    var panel: OutputPanel = .{
        .tabs = &.{
            .{ .title = "PROBLEMS", .badge = 2 },
            .{ .title = "OUTPUT" },
            .{ .title = "TERMINAL" },
        },
        .active_tab = 1,
        .channel = "zls",
        .lines = &.{
            .{ .timestamp = "10:14:01", .source = "zls", .message = "indexed 482 files", .severity = .info },
            .{ .timestamp = "10:14:03", .source = "build", .message = "unused variable 'tmp'", .severity = .warning },
            .{ .timestamp = "10:14:05", .source = "build", .message = "expected type 'u16'", .severity = .err },
        },
    };
    const area = Rect.init(0, 0, 56, 6);

    try testing.expectEqual(@as(usize, 1), panel.errorCount());
    try testing.expectEqual(@as(u16, 4), panel.contentArea(area).height);

    // Tab switches to TERMINAL.
    try testing.expect(panel.handleKey(.{ .code = .tab }, area));
    try testing.expectEqual(@as(usize, 2), panel.active_tab);
    try testing.expectEqual(OutputPanelAction.switch_tab, panel.takeAction().?);

    // `m` toggles maximize.
    try testing.expect(panel.handleKey(.{ .code = .{ .char = 'm' } }, area));
    try testing.expect(panel.maximized);
    try testing.expectEqual(OutputPanelAction.toggle_maximize, panel.takeAction().?);

    // Clicking first tab selects PROBLEMS.
    try testing.expect(panel.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(usize, 0), panel.active_tab);

    // Clicking close button `[×]` emits close.
    try testing.expect(panel.handleMouse(.{ .col = 54, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(OutputPanelAction.close, panel.takeAction().?);

    // Wide UTF-8 log renders safely.
    const wide_panel: OutputPanel = .{
        .tabs = &.{.{ .title = "出力" }},
        .lines = &.{.{ .message = "ビルド完了", .severity = .info }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 30, 4));
    defer buf.deinit();
    wide_panel.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, panel, "");
    try expectRender(testing.allocator, 1, 1, OutputPanel{}, " ");
}
