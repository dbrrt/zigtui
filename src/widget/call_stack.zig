//! `CallStack`: the calls that led here, the innermost first. Runs of frames
//! from libraries are folded into one row.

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

pub const StackFrame = struct {
    function: []const u8,
    /// Such as `src/orders.zig:31`.
    place: []const u8 = "",
    /// It is not code of the program itself.
    library: bool = false,
};

pub const CallStack = struct {
    frames: []const StackFrame = &.{},
    /// Counted in rows, see `frameAt`.
    selected: usize = 0,
    offset: usize = 0,
    /// Show frames of libraries one by one.
    show_library: bool = false,
    /// Index into `frames`.
    opened: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    number_style: Style = Style.default.withDim(),
    place_style: Style = Style.default.withFg(.cyan),
    library_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const Run = struct { frame: usize, len: usize };

    /// The frame to show, once.
    pub fn takeOpened(self: *CallStack) ?usize {
        return rows.take(&self.opened);
    }

    fn runFrom(self: CallStack, frame: usize) Run {
        var to = frame + 1;
        if (!self.show_library and self.frames[frame].library) {
            while (to < self.frames.len and self.frames[to].library) to += 1;
        }
        return .{ .frame = frame, .len = to - frame };
    }

    fn rowCount(self: CallStack) usize {
        var n: usize = 0;
        var at: usize = 0;
        while (at < self.frames.len) : (n += 1) at += self.runFrom(at).len;
        return n;
    }

    fn runAt(self: CallStack, row: usize) ?Run {
        var at: usize = 0;
        var k: usize = 0;
        while (at < self.frames.len) : (k += 1) {
            const run = self.runFrom(at);
            if (k == row) return run;
            at += run.len;
        }
        return null;
    }

    /// The first frame of a row.
    pub fn frameAt(self: CallStack, row: usize) ?usize {
        return (self.runAt(row) orelse return null).frame;
    }

    fn open(self: *CallStack, height: u16) void {
        const run = self.runAt(@min(self.selected, self.rowCount() -| 1)) orelse return;
        if (run.len > 1) self.showLibrary(true, height) else self.opened = run.frame;
    }

    /// Stays at the same frame.
    fn showLibrary(self: *CallStack, on: bool, height: u16) void {
        const frame = self.frameAt(@min(self.selected, self.rowCount() -| 1)) orelse 0;
        self.show_library = on;
        self.selected = 0;
        while (self.runAt(self.selected)) |run| : (self.selected += 1) {
            if (run.frame + run.len > frame) break;
        }
        self.offset = rows.viewport(self, self.rowCount(), height).reveal(self.selected);
    }

    /// Enter opens a frame, or unfolds a run of them. `l` shows and hides
    /// the frames of libraries.
    pub fn handleKey(self: *CallStack, key: Key, area: Rect) bool {
        if (!self.focused or self.frames.len == 0) return false;
        if (key.is(.enter)) {
            self.open(area.height);
        } else if (key.matches('l', .{})) {
            self.showLibrary(!self.show_library, area.height);
        } else return rows.handleKey(self, key, self.rowCount(), area.height);
        return true;
    }

    /// A click selects, a double click opens or unfolds, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *CallStack, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.rowCount());
        if (hit == .row and event.clicks == 2) self.open(area.height);
        return hit != .none;
    }

    pub fn render(self: CallStack, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.frames.len == 0) return;
        buf.fill(area, " ", self.style);
        const n = self.rowCount();
        const digits: u16 = @intCast(std.fmt.count("{d}", .{self.frames.len - 1}));
        var it = rows.visible(self, n, area);
        while (it.next()) |row| {
            const run = self.runAt(row.index).?;
            const frame = self.frames[run.frame];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, n - 1), buf);
            var scratch: [24]u8 = undefined;
            var rest = rows.number(row.rect, std.fmt.bufPrint(&scratch, "{d}", .{run.frame}) catch unreachable, digits, self.number_style.over(base), buf);
            if (run.len > 1) {
                _ = rows.leftFmt(rest, "⋯ {d} library frames", .{run.len}, self.library_style.over(base), buf);
                continue;
            }
            rest = rows.right(rest, frame.place, @min(text.width(frame.function), 12), self.place_style.over(base), buf);
            rows.cut(rest, frame.function, if (frame.library) self.library_style.over(base) else base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "library frames are one row until they are opened" {
    var stack: CallStack = .{ .frames = &.{
        .{ .function = "boil", .place = "pot.zig:4" },
        .{ .function = "sort", .library = true },
        .{ .function = "less", .library = true },
        .{ .function = "main", .place = "main.zig:9" },
    } };
    const area: Rect = .init(0, 0, 22, 4);
    try expectRender(testing.allocator, 22, 4, stack,
        \\0 boil       pot.zig:4
        \\1 ⋯ 2 library frames
        \\3 main      main.zig:9
    );
    _ = stack.handleKey(.{ .code = .end }, area);
    _ = stack.handleKey(.{ .code = .{ .char = 'l' } }, area);
    try testing.expectEqual(3, stack.selected);
    _ = stack.handleKey(.{ .code = .{ .char = 'l' } }, area);
    _ = stack.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(3, stack.takeOpened());
}
