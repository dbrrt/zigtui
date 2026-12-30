//! `ProcessList`: running programs as a tree, with what each one takes.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Process = struct {
    pid: u32,
    name: []const u8,
    /// Steps below the first ancestor. Children follow their parent.
    depth: u16 = 0,
    /// 100 is one core.
    cpu: f64 = 0,
    bytes: u64 = 0,
    user: []const u8 = "",
    state: enum { running, sleeping, stopped, zombie } = .sleeping,
};

pub const ProcessList = struct {
    processes: []const Process = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// From these percent on, a program is marked.
    busy_from: f64 = 80,
    focused: bool = true,
    style: Style = .{},
    running_style: Style = Style.default.withFg(.green),
    busy_style: Style = Style.default.withFg(.red),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The index in `processes`.
    pub const Request = union(enum) { end: usize, kill: usize, open: usize };

    pub fn takeRequest(self: *ProcessList) ?Request {
        return rows.take(&self.request);
    }

    fn list(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    /// `x` asks to end a program, `X` to kill it, and Enter opens it.
    pub fn handleKey(self: *ProcessList, key: Key, area: Rect) bool {
        const n = self.processes.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('x', .{})) {
            self.request = .{ .end = at };
        } else if (key.matches('X', .{})) {
            self.request = .{ .kill = at };
        } else return rows.handleKey(self, key, n, list(area).height);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *ProcessList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, list(area), self.processes.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    pub fn render(self: ProcessList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.processes.len == 0) return;
        buf.fill(area, " ", self.style);
        const inside = list(area);
        const users = if (area.width >= 50) rows.widest(self.processes, "user", 10) else 0;
        const numbers: u16 = if (area.width >= 36) 14 else 0;
        const meta = self.meta_style.over(self.style);
        if (inside.height < area.height) {
            const head = rows.rowRect(area, 0);
            const rest = rows.number(head, "pid", 7, meta, buf);
            _ = rows.left(rest, "  program", meta, buf);
            if (numbers > 0) _ = rows.number(rows.number(rows.skip(head, area.width - numbers), "cpu", 5, meta, buf), "memory", 8, meta, buf);
        }
        var it = rows.visible(self, self.processes.len, inside);
        while (it.next()) |row| {
            const process = self.processes[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.processes.len - 1), buf);
            const dim = self.meta_style.over(base);
            var a: [32]u8 = undefined;
            var rest = rows.number(row.rect, std.fmt.bufPrint(&a, "{d}", .{process.pid}) catch "", 7, dim, buf);
            const symbol: []const u8, const st = switch (process.state) {
                .running => .{ "●", self.running_style },
                .sleeping => .{ "○", self.meta_style },
                .stopped => .{ "■", self.warning_style },
                .zombie => .{ "✗", self.busy_style },
            };
            rest = rows.skip(rows.left(rest, symbol, st.over(base), buf), 1);
            if (numbers > 0) {
                const cpu = if (process.cpu > 0) @min(process.cpu, 99999) else 0;
                const tail = rows.number(rows.skip(rest, rest.width - numbers), std.fmt.bufPrint(&a, "{d:.0}%", .{cpu}) catch "", 5, if (cpu >= self.busy_from) self.busy_style.over(base).withBold() else base, buf);
                _ = rows.number(tail, format.size(process.bytes, &a), 8, base, buf);
                rest = rows.first(rest, rest.width - numbers - 1);
            }
            if (users > 0) {
                rows.cut(rows.skip(rest, rest.width - users), process.user, dim, buf);
                rest = rows.first(rest, rest.width - users - 1);
            }
            if (process.depth > 0) rest = rows.left(rows.skip(rest, @as(usize, process.depth - 1) * 2), "╰ ", dim, buf);
            rows.cut(rest, process.name, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a tree of programs" {
    var list: ProcessList = .{ .processes = &.{
        .{ .pid = 1, .name = "init" },
        .{ .pid = 214, .name = "kitchen", .depth = 1, .cpu = 91, .bytes = 2048, .state = .running },
    } };
    try expectRender(testing.allocator, 38, 3, list,
        \\    pid   program         cpu   memory
        \\      1 ○ init             0%      0 B
        \\    214 ● ╰ kitchen       91%  2.0 KiB
    );
    const area: Rect = .init(0, 0, 38, 3);
    _ = list.handleKey(.{ .code = .down }, area);
    _ = list.handleKey(.{ .code = .{ .char = 'x' } }, area);
    try testing.expectEqual(ProcessList.Request{ .end = 1 }, list.takeRequest().?);
}
