//! `DebugToolbar`: VS Code-style debugger execution bar with Continue/Pause,
//! Step Over, Step Into, Step Out, Restart, and Stop controls, session status
//! badge, and current pause location.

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

pub const DebugState = enum {
    stopped,
    running,
    paused,
};

pub const DebugCommand = enum {
    continue_or_pause,
    step_over,
    step_into,
    step_out,
    restart,
    stop,
};

pub const DebugToolbar = struct {
    session: []const u8 = "Debug",
    state: DebugState = .paused,
    /// Optional stop location shown on the right (e.g. "main.zig:42").
    location: []const u8 = "",
    selected: usize = 0,
    command: ?DebugCommand = null,
    show_labels: bool = false,
    focused: bool = true,
    style: Style = .{},
    running_style: Style = Style.default.withFg(.green).withBold(),
    paused_style: Style = Style.default.withFg(.yellow).withBold(),
    stopped_style: Style = Style.default.withDim(),
    control_style: Style = Style.default.withFg(.cyan).withBold(),
    stop_style: Style = Style.default.withFg(.red).withBold(),
    disabled_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    const ControlDef = struct {
        cmd: DebugCommand,
        glyph: []const u8,
        label: []const u8,
    };

    const control_count = 6;

    /// Returns the pending debugger command, once.
    pub fn takeCommand(self: *DebugToolbar) ?DebugCommand {
        return rows.take(&self.command);
    }

    /// Whether `cmd` is currently enabled given `state`.
    pub fn isEnabled(self: DebugToolbar, cmd: DebugCommand) bool {
        return switch (self.state) {
            .stopped => cmd == .continue_or_pause or cmd == .restart,
            .running => cmd == .continue_or_pause or cmd == .restart or cmd == .stop,
            .paused => true,
        };
    }

    fn controlDef(self: DebugToolbar, idx: usize) ControlDef {
        return switch (idx) {
            0 => if (self.state == .running)
                .{ .cmd = .continue_or_pause, .glyph = "⏸", .label = "Pause" }
            else
                .{ .cmd = .continue_or_pause, .glyph = "▶", .label = "Continue" },
            1 => .{ .cmd = .step_over, .glyph = "↷", .label = "Over" },
            2 => .{ .cmd = .step_into, .glyph = "↓", .label = "Into" },
            3 => .{ .cmd = .step_out, .glyph = "↑", .label = "Out" },
            4 => .{ .cmd = .restart, .glyph = "↺", .label = "Restart" },
            else => .{ .cmd = .stop, .glyph = "■", .label = "Stop" },
        };
    }

    const ButtonSpan = struct {
        index: usize,
        cmd: DebugCommand,
        x: u16,
        width: u16,
    };

    fn statusBadge(state: DebugState) []const u8 {
        return switch (state) {
            .running => "● RUN",
            .paused => "⏸ PAUSED",
            .stopped => "○ STOP",
        };
    }

    fn computeButtons(self: DebugToolbar, area: Rect, out: *[control_count]ButtonSpan) []const ButtonSpan {
        if (area.isEmpty()) return out[0..0];
        var x = area.x;
        const badge_w = text.width(statusBadge(self.state));
        if (area.width > badge_w + 16) {
            x +|= badge_w +| 2;
        }
        var n: usize = 0;
        for (0..control_count) |i| {
            const def = self.controlDef(i);
            var w: u16 = text.width(def.glyph) +| 2;
            if (self.show_labels) w +|= text.width(def.label) +| 1;
            if (x +| w > area.right()) break;
            out[n] = .{ .index = i, .cmd = def.cmd, .x = x, .width = w };
            n += 1;
            x +|= w +| 1;
        }
        return out[0..n];
    }

    fn trigger(self: *DebugToolbar, cmd: DebugCommand) bool {
        if (!self.isEnabled(cmd)) return false;
        self.command = cmd;
        return true;
    }

    pub fn handleKey(self: *DebugToolbar, key: Key) bool {
        if (!self.focused) return false;
        const cur = @min(self.selected, control_count - 1);

        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, control_count - 1);
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            return self.trigger(self.controlDef(cur).cmd);
        }
        // Standard debugger shortcuts (F5, F10, F11, Shift+F11, Shift+F5, plus letter keys).
        if (key.code == .f) {
            return switch (key.code.f) {
                5 => self.trigger(if (key.mods.shift) .stop else .continue_or_pause),
                10 => self.trigger(.step_over),
                11 => self.trigger(if (key.mods.shift) .step_out else .step_into),
                else => false,
            };
        }
        if (key.matches('c', .{})) return self.trigger(.continue_or_pause);
        if (key.matches('n', .{})) return self.trigger(.step_over);
        if (key.matches('i', .{})) return self.trigger(.step_into);
        if (key.matches('o', .{})) return self.trigger(.step_out);
        if (key.matches('r', .{})) return self.trigger(.restart);
        if (key.matches('s', .{})) return self.trigger(.stop);
        return false;
    }

    pub fn handleMouse(self: *DebugToolbar, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.row != area.y or !event.isLeft(.press)) return false;
        var spans: [control_count]ButtonSpan = undefined;
        const btns = self.computeButtons(area, &spans);
        for (btns) |b| {
            if (event.col >= b.x and event.col < b.x + b.width) {
                self.selected = b.index;
                return self.trigger(b.cmd);
            }
        }
        return false;
    }

    pub fn render(self: DebugToolbar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const state_st = switch (self.state) {
            .running => self.running_style.over(self.style),
            .paused => self.paused_style.over(self.style),
            .stopped => self.stopped_style.over(self.style),
        };
        const badge = statusBadge(self.state);
        const badge_w = text.width(badge);
        if (area.width > badge_w + 16) {
            _ = buf.setString(area.x, area.y, badge, area.width, state_st);
        }

        const cur = @min(self.selected, control_count - 1);
        var spans: [control_count]ButtonSpan = undefined;
        const btns = self.computeButtons(area, &spans);
        var right_after: u16 = area.x;
        for (btns) |b| {
            const def = self.controlDef(b.index);
            const enabled = self.isEnabled(b.cmd);
            const is_sel = (b.index == cur and self.focused);
            const base_st = if (is_sel)
                self.selected_style.over(self.style)
            else if (!enabled)
                self.disabled_style.over(self.style)
            else if (b.cmd == .stop)
                self.stop_style.over(self.style)
            else
                self.control_style.over(self.style);

            const rect = Rect.init(b.x, area.y, b.width, 1);
            buf.fill(rect, " ", base_st);
            var inner = Rect.init(b.x + 1, area.y, b.width -| 2, 1);
            inner = rows.left(inner, def.glyph, base_st, buf);
            if (self.show_labels and !inner.isEmpty()) {
                inner = rows.left(inner, " ", base_st, buf);
                rows.cut(inner, def.label, base_st, buf);
            }
            right_after = b.x + b.width;
        }

        // Right-aligned session and stop location.
        if (right_after + 3 < area.right()) {
            const rem = Rect.init(right_after + 1, area.y, area.right() - (right_after + 1), 1);
            const meta = self.meta_style.over(self.style);
            if (self.location.len > 0 and self.session.len > 0) {
                _ = rows.rightFmt(rem, 0, "{s} · {s}", .{ self.session, self.location }, meta, buf);
            } else if (self.location.len > 0) {
                _ = rows.right(rem, self.location, 0, meta, buf);
            } else if (self.session.len > 0) {
                _ = rows.right(rem, self.session, 0, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "debug toolbar dispatches step commands and respects debug state" {
    var tb: DebugToolbar = .{
        .session = "lldb",
        .state = .paused,
        .location = "main.zig:42",
    };

    try testing.expect(tb.isEnabled(.step_over));
    try testing.expect(tb.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), tb.selected);
    try testing.expect(tb.handleKey(.{ .code = .enter }));
    try testing.expectEqual(DebugCommand.step_over, tb.takeCommand().?);

    // Direct shortcut for step into.
    try testing.expect(tb.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(DebugCommand.step_into, tb.takeCommand().?);

    // When running, step commands are disabled while stop remains enabled.
    tb.state = .running;
    try testing.expect(!tb.isEnabled(.step_over));
    try testing.expect(!tb.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(tb.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(DebugCommand.stop, tb.takeCommand().?);

    // Mouse click triggers first control (Continue/Pause).
    const area = Rect.init(0, 0, 56, 1);
    try testing.expect(tb.handleMouse(.{ .col = 8, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(DebugCommand.continue_or_pause, tb.takeCommand().?);

    // Wide UTF-8 session label renders safely.
    const wide_tb: DebugToolbar = .{ .session = "デバッグ", .location = "設定.zig:9" };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 44, 1));
    defer buf.deinit();
    wide_tb.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, tb, "");
    try expectRender(testing.allocator, 1, 1, DebugToolbar{}, " ");
}
