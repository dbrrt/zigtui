//! Where a sample is drawn. A sample runs from the start for every frame and
//! every event, and keeps what has to last with `keep`:
//!
//! ```zig
//! pub fn draw(s: *Stage) !void {
//!     try s.widget(zui.List{ .items = &.{ "Ramen", "Pasta" } });
//! }
//! ```

const std = @import("std");
const zui = @import("zui");

const Buffer = zui.Buffer;
const Rect = zui.Rect;

pub const Stage = struct {
    /// Milliseconds between the ticks that a sample gets.
    pub const tick_ms = 100;

    /// Lives as long as the sample.
    arena: std.mem.Allocator,
    io: std.Io,
    buf: *Buffer,
    /// The part of `buf` for the sample.
    area: Rect,
    /// The widget the sample is about. It gets the events.
    name: []const u8,
    event: ?zui.Event = null,
    /// Whether the widget consumed the event.
    consumed: bool = false,
    /// The first run, to set things up.
    first: bool = true,
    kept: std.ArrayList(*anyopaque) = .empty,
    next: usize = 0,
    subject: ?Subject = null,
    /// For the styles that the sample leaves at their default.
    theme: ?zui.Theme = null,
    /// Puts extreme numbers into the widgets before each frame, for the tests.
    scramble: ?std.Random = null,

    /// The widget the sample is about, for changing its options.
    pub const Subject = struct {
        pointer: *anyopaque,
        options: []const Option,
    };

    /// Runs a sample: once to show it, or to pass an event to it.
    pub fn run(self: *Stage, sample: Sample, event: ?zui.Event) !void {
        self.event = event;
        self.consumed = false;
        self.next = 0;
        try sample.draw(self);
        self.first = false;
    }

    /// Keeps a widget or another value from the first run on, and returns the
    /// same pointer in each run. What it points to may be new each time, so
    /// pointers are taken from `value`, but not those to text.
    pub fn keep(self: *Stage, value: anytype) !*@TypeOf(value) {
        const first = self.next == self.kept.items.len;
        const pointer = try self.once(value);
        if (!first) refresh(@TypeOf(value), pointer, &value);
        return pointer;
    }

    /// Keeps a value exactly as it is, for what has memory of its own.
    /// `value` is still worked out in every run: put what has an effect
    /// behind `if (s.first)`.
    pub fn once(self: *Stage, value: anytype) !*@TypeOf(value) {
        const T = @TypeOf(value);
        defer self.next += 1;
        if (self.next < self.kept.items.len) return @ptrCast(@alignCast(self.kept.items[self.next]));
        const pointer = try self.arena.create(T);
        pointer.* = value;
        try self.kept.append(self.arena, @ptrCast(pointer));
        return pointer;
    }

    fn refresh(comptime T: type, kept: *T, value: *const T) void {
        @setEvalBranchQuota(100_000);
        if (!comptime hasPointers(T)) return;
        switch (@typeInfo(T)) {
            .@"struct" => |info| inline for (info.fields) |field| {
                if (!field.is_comptime) refresh(field.type, &@field(kept, field.name), &@field(value, field.name));
            },
            .array => for (kept, value) |*to, *from| refresh(std.meta.Child(T), to, from),
            else => kept.* = value.*,
        }
    }

    fn hasPointers(comptime T: type) bool {
        @setEvalBranchQuota(100_000);
        return switch (@typeInfo(T)) {
            .pointer => |info| info.child != u8,
            .optional => |info| hasPointers(info.child),
            .array => |info| hasPointers(info.child),
            .@"struct" => |info| for (info.fields) |field| {
                if (hasPointers(field.type)) break true;
            } else false,
            .@"union" => |info| for (info.fields) |field| {
                if (hasPointers(field.type)) break true;
            } else false,
            else => false,
        };
    }

    /// Keeps a widget and shows it on the whole stage.
    pub fn widget(self: *Stage, value: anytype) !void {
        _ = try self.on(self.area, value);
    }

    /// Keeps a widget and shows it in a part.
    pub fn on(self: *Stage, area: Rect, value: anytype) !*@TypeOf(value) {
        const pointer = try self.keep(value);
        try self.show(pointer, area);
        return pointer;
    }

    /// Shows a widget that was kept. The one the sample is about first gets
    /// the event.
    pub fn show(self: *Stage, pointer: anytype, area: Rect) !void {
        const T = @TypeOf(pointer.*);
        if (self.scramble) |random| try self.scrambleValue(T, pointer, random);
        if (comptime @typeInfo(T) == .@"struct") {
            if (isNamed(T, self.name) and (self.subject == null or self.subject.?.pointer == @as(*anyopaque, @ptrCast(pointer)))) {
                self.subject = .{ .pointer = @ptrCast(pointer), .options = comptime optionsOf(T) };
                if (self.event) |event| try self.send(pointer, area, event);
            }
        }
        if (comptime @typeInfo(T) == .@"struct") if (self.theme) |theme| return theme.apply(pointer.*).render(area, self.buf);
        pointer.render(area, self.buf);
    }

    /// Changes some of the numbers in a value. Slices are copied first, since
    /// the data of a sample is constant.
    fn scrambleValue(self: *Stage, comptime T: type, value: *T, random: std.Random) std.mem.Allocator.Error!void {
        @setEvalBranchQuota(100_000);
        const now = random.uintLessThan(u8, 4) == 0;
        switch (@typeInfo(T)) {
            .float => if (now) {
                const extremes = [_]T{ std.math.nan(T), std.math.inf(T), -std.math.inf(T), std.math.floatMax(T), -std.math.floatMax(T), std.math.floatMin(T), 0, -1, 1, 1e9 };
                value.* = extremes[random.uintLessThan(usize, extremes.len)];
            },
            .int => |int| if (now and int.bits >= 16) {
                const extremes = [_]T{ std.math.minInt(T), std.math.maxInt(T), std.math.maxInt(T) - 1, 0, 1 };
                value.* = extremes[random.uintLessThan(usize, extremes.len)];
            },
            .optional => |info| if (value.*) |*some| try self.scrambleValue(info.child, some, random),
            .array => |info| if (info.child != u8) for (value) |*item| try self.scrambleValue(info.child, item, random),
            .pointer => |info| if (info.size == .slice and info.child != u8 and info.sentinel_ptr == null and comptime hasNumbers(info.child)) {
                const copy = try self.arena.dupe(info.child, value.*);
                for (copy) |*item| try self.scrambleValue(info.child, item, random);
                value.* = copy;
            },
            .@"struct" => |info| if (comptime !isGuarded(T)) inline for (info.fields) |field| {
                if (!field.is_comptime and comptime !isInternal(T, field)) try self.scrambleValue(field.type, &@field(value, field.name), random);
            },
            else => {},
        }
    }

    fn hasNumbers(comptime T: type) bool {
        @setEvalBranchQuota(100_000);
        return switch (@typeInfo(T)) {
            .float, .int => true,
            .optional => |info| hasNumbers(info.child),
            .@"struct" => |info| !isGuarded(T) and for (info.fields) |field| {
                if (hasNumbers(field.type)) break true;
            } else false,
            else => false,
        };
    }

    /// Whether the fields of a type depend on each other, so that not every
    /// value is a valid one.
    fn isGuarded(comptime T: type) bool {
        return @typeInfo(T).@"struct".layout == .@"packed" or T == Rect or T == zui.Date or T == zui.Style or T == zui.Key or T == zui.TableSource or T == std.Io.Dir or @hasDecl(T, "deinit") or @hasField(T, "capacity") or (@hasField(T, "start") and @hasField(T, "len"));
    }

    fn isNamed(comptime T: type, name: []const u8) bool {
        const full = @typeName(T);
        const end = std.mem.indexOfScalar(u8, full, '(') orelse full.len;
        const start = if (std.mem.lastIndexOfScalar(u8, full[0..end], '.')) |i| i + 1 else 0;
        // `FormOf` makes the type of a `Form`.
        const found = if (end < full.len and std.mem.endsWith(u8, full[start..end], "Of") and !std.mem.endsWith(u8, name, "Of")) full[start .. end - 2] else full[start..end];
        return std.mem.eql(u8, found, name);
    }

    /// Calls the handler of a widget, whatever else it takes.
    fn send(self: *Stage, pointer: anytype, area: Rect, event: zui.Event) !void {
        const T = @TypeOf(pointer.*);
        switch (event) {
            .key => |key| if (@hasDecl(T, "handleKey")) try self.call(T.handleKey, pointer, key, area),
            .mouse => |mouse| if (@hasDecl(T, "handleMouse")) try self.call(T.handleMouse, pointer, mouse, area),
            .tick => advance(pointer),
            else => {},
        }
    }

    /// Moves on what is animated, by the time between two ticks.
    fn advance(pointer: anytype) void {
        const T = @TypeOf(pointer.*);
        if (@hasDecl(T, "tick")) pointer.tick();
        if (@hasDecl(T, "advance")) _ = pointer.advance(tick_ms);
        inline for (.{ "step", "indeterminate" }) |name| {
            if (@hasField(T, name) and @FieldType(T, name) == ?usize) {
                if (@field(pointer, name)) |step| @field(pointer, name) = step +% 1;
            }
        }
    }

    fn call(self: *Stage, comptime handler: anytype, pointer: anytype, payload: anytype, area: Rect) !void {
        const params = @typeInfo(@TypeOf(handler)).@"fn".params;
        // Those that take a function of the app are for the sample to call.
        inline for (params) |param| if (param.type == null) return;
        var args: std.meta.ArgsTuple(@TypeOf(handler)) = undefined;
        comptime var areas = 0;
        inline for (params, 0..) |param, i| {
            const P = param.type.?;
            if (i == 0) {
                args[i] = if (@typeInfo(P) == .pointer) pointer else pointer.*;
            } else if (P == @TypeOf(payload)) {
                args[i] = payload;
            } else if (P == std.Io) {
                args[i] = self.io;
            } else {
                args[i] = if (areas == 0) area else self.popupArea(pointer, area);
                areas += 1;
            }
        }
        const result = @call(.auto, handler, args);
        const value = if (@typeInfo(@TypeOf(result)) == .error_union) try result else result;
        self.consumed = switch (@typeInfo(@TypeOf(value))) {
            .bool => value,
            .optional => value != null,
            else => false,
        };
    }

    fn popupArea(self: *Stage, pointer: anytype, area: Rect) Rect {
        if (@hasDecl(@TypeOf(pointer.*), "popupArea")) return pointer.popupArea(area, self.area);
        return self.area;
    }

    /// A part of the stage, by its place from the upper left corner.
    pub fn at(self: *const Stage, x: u16, y: u16, width: u16, height: u16) Rect {
        return self.area.intersection(.init(self.area.x + x, self.area.y + y, width, height));
    }

    pub fn text(self: *Stage, x: u16, y: u16, content: []const u8) void {
        const room = self.at(x, y, self.area.width, 1);
        if (!room.isEmpty()) _ = self.buf.setString(room.x, room.y, content, room.width, .{});
    }
};

pub const Sample = struct {
    name: []const u8,
    /// What it is meant to be drawn at.
    size: zui.Size,
    draw: *const fn (*Stage) anyerror!void,
};

/// A field that can be changed while the widget is shown.
pub const Option = struct {
    name: []const u8,
    kind: union(enum) {
        flag,
        /// The names, for an enum.
        choice: []const []const u8,
        number: struct { min: i64, max: i64 },
    },
    get: *const fn (*const anyopaque) i64,
    set: *const fn (*anyopaque, i64) void,
};

/// Numbers that only the widget may set, such as how much of its storage is
/// in use.
fn isInternal(comptime T: type, comptime field: std.builtin.Type.StructField) bool {
    if (std.mem.eql(u8, field.name, "ends")) return true;
    if (@typeInfo(field.type) != .int) return false;
    for ([_][]const u8{ "len", "depth", "active" }) |name| if (std.mem.eql(u8, field.name, name)) return true;
    if (std.mem.startsWith(u8, field.name, "n_") or std.mem.endsWith(u8, field.name, "_len")) return true;
    // An offset into the text.
    return @hasDecl(T, "setText") and std.mem.eql(u8, field.name, "cursor");
}

fn optionsOf(comptime T: type) []const Option {
    comptime {
        @setEvalBranchQuota(20_000);
        var out: []const Option = &.{};
        for (@typeInfo(T).@"struct".fields) |field| {
            if (isInternal(T, field)) continue;
            const Access = struct {
                fn value(p: *const anyopaque) *const field.type {
                    return &@field(@as(*const T, @ptrCast(@alignCast(p))), field.name);
                }
                fn get(p: *const anyopaque) i64 {
                    return switch (@typeInfo(field.type)) {
                        .bool => @intFromBool(value(p).*),
                        .int => std.math.cast(i64, value(p).*) orelse 0,
                        .@"enum" => |e| inline for (e.fields, 0..) |f, i| {
                            if (value(p).* == @field(field.type, f.name)) break @intCast(i);
                        } else 0,
                        else => unreachable,
                    };
                }
                fn set(p: *anyopaque, to: i64) void {
                    const target: *field.type = @constCast(value(p));
                    switch (@typeInfo(field.type)) {
                        .bool => target.* = to != 0,
                        .int => target.* = std.math.cast(field.type, to) orelse return,
                        .@"enum" => |e| inline for (e.fields, 0..) |f, i| {
                            if (to == i) target.* = @field(field.type, f.name);
                        },
                        else => unreachable,
                    }
                }
            };
            const kind: @FieldType(Option, "kind") = switch (@typeInfo(field.type)) {
                .bool => .flag,
                .int => |int| if (int.bits < 8) continue else .{ .number = .{ .min = if (int.signedness == .signed) -1000 else 0, .max = if (int.bits == 8) 100 else 1000 } },
                .@"enum" => .{ .choice = std.meta.fieldNames(field.type) },
                else => continue,
            };
            out = out ++ &[_]Option{.{ .name = field.name, .kind = kind, .get = Access.get, .set = Access.set }};
        }
        return out;
    }
}
