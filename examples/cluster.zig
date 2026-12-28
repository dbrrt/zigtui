//! A dashboard for a cluster, with made up numbers: tiles, load over time,
//! the state of each node, and a table of services that can be sorted.

const std = @import("std");
const zui = @import("zui");

const Rect = zui.Rect;
const Style = zui.Style;
const tick_ms = 500;
const history = 120;

const Service = struct { name: []const u8, replicas: u8, load: f64 = 0, requests: f64 = 0, errors: u32 = 0 };

const columns = [_]zui.TableColumn{
    .{ .title = "Service" },
    .{ .title = "Replicas", .width = .{ .length = 9 }, .alignment = .right },
    .{ .title = "CPU %", .width = .{ .length = 6 }, .alignment = .right },
    .{ .title = "Requests/s", .width = .{ .length = 11 }, .alignment = .right },
    .{ .title = "Errors", .width = .{ .length = 7 }, .alignment = .right },
};

const Model = struct {
    prng: std.Random.DefaultPrng = .init(7),
    services: [8]Service = .{
        .{ .name = "orders", .replicas = 6 },   .{ .name = "kitchen", .replicas = 4 },
        .{ .name = "payments", .replicas = 3 }, .{ .name = "menu", .replicas = 2 },
        .{ .name = "search", .replicas = 3 },   .{ .name = "mail", .replicas = 1 },
        .{ .name = "stock", .replicas = 2 },    .{ .name = "login", .replicas = 2 },
    },
    order: [8]usize = undefined,
    table: zui.Table = .{ .columns = &columns, .selected = 0, .sortable = true, .sort = .{ .column = 2, .descending = true }, .selected_style = Style.default.withReverse() },
    names: [48][8]u8 = undefined,
    nodes: [48]zui.StatusItem = undefined,
    grid: zui.StatusGrid = .{ .items = &.{} },
    cpu: [history]f64 = @splat(0),
    memory: [history]f64 = @splat(0),
    requests: [history]f64 = @splat(0),
    on_grid: bool = false,
    paused: bool = false,
    help: zui.HelpOverlay = .{ .items = &.{
        .{ .keys = &.{"tab"}, .description = "Go to the nodes or the services" },
        .{ .keys = &.{"s"}, .description = "Sort by the next column" },
        .{ .keys = &.{"r"}, .description = "Turn the order around" },
        .{ .keys = &.{"n"}, .description = "Next node with a problem" },
        .{ .keys = &.{"space"}, .description = "Pause" },
        .{ .keys = &.{"q"}, .description = "Quit" },
    } },
    table_area: Rect = .{},
    grid_area: Rect = .{},
    screen: Rect = .{},

    fn init(self: *Model) void {
        self.* = .{};
        for (&self.nodes, &self.names, 0..) |*node, *name, i|
            node.* = .{ .name = std.fmt.bufPrint(name, "node-{d:0>2}", .{i + 1}) catch unreachable };
        self.grid.items = &self.nodes;
        for (0..history) |_| self.advance();
    }

    /// Where the table gets its cells from.
    fn source(self: *const Model) zui.TableSource {
        return .{ .context = self, .count = self.services.len, .cellAt = cellAt };
    }

    fn cellAt(context: *const anyopaque, row: usize, column: usize, scratch: []u8) zui.Content {
        const self: *const Model = @ptrCast(@alignCast(context));
        const service = self.services[row];
        return .{ .text = switch (column) {
            0 => service.name,
            1 => std.fmt.bufPrint(scratch, "{d}", .{service.replicas}),
            2 => std.fmt.bufPrint(scratch, "{d:.0}", .{service.load}),
            3 => std.fmt.bufPrint(scratch, "{d:.0}", .{service.requests}),
            else => std.fmt.bufPrint(scratch, "{d}", .{service.errors}),
        } catch "" };
    }

    fn advance(self: *Model) void {
        const random = self.prng.random();
        var load: f64 = 0;
        var requests: f64 = 0;
        for (&self.services) |*service| {
            service.load = std.math.clamp(service.load + random.floatNorm(f64) * 6 + (45 - service.load) * 0.05, 1, 99);
            service.requests = service.load * @as(f64, @floatFromInt(service.replicas)) * 3;
            service.errors += @intFromBool(random.uintLessThan(u8, 40) == 0);
            load += service.load;
            requests += service.requests;
        }
        push(&self.cpu, load / self.services.len);
        push(&self.memory, std.math.clamp(self.memory[history - 1] + random.floatNorm(f64) + (62 - self.memory[history - 1]) * 0.1, 0, 100));
        push(&self.requests, requests);

        const node = &self.nodes[random.uintLessThan(usize, self.nodes.len)];
        node.level = switch (random.uintLessThan(u8, 12)) {
            0 => .danger,
            1 => .warning,
            else => .success,
        };
        node.detail = switch (node.level) {
            .danger => "does not answer",
            .warning => "disk almost full",
            else => "",
        };
        self.table.source = self.source();
        self.table.applySort(&self.order);
    }

    fn push(values: *[history]f64, value: f64) void {
        std.mem.copyForwards(f64, values[0 .. history - 1], values[1..]);
        values[history - 1] = value;
    }

    /// Against the average of the minute before.
    fn change(values: *const [history]f64) f64 {
        var before: f64 = 0;
        for (values[0 .. history / 2]) |v| before += v / (history / 2);
        return if (before == 0) 0 else (values[history - 1] - before) / before * 100;
    }

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| {
                if (key.matches('q', .{}) or key.matches('c', .{ .ctrl = true })) return .quit;
                if (self.help.handleKey(key, self.screen)) return .none;
                if (key.is(.tab)) {
                    self.on_grid = !self.on_grid;
                    self.grid.focused = self.on_grid;
                } else if (self.on_grid and self.grid.handleKey(key, self.grid_area)) {
                    //
                } else if (!self.on_grid and self.table.handleKey(key)) {
                    //
                } else if (key.code == .char) switch (key.code.char) {
                    's' => self.sortBy((self.table.sort.?.column + 1) % columns.len, true),
                    'r' => self.sortBy(self.table.sort.?.column, !self.table.sort.?.descending),
                    ' ' => self.paused = !self.paused,
                    '?' => self.help.open(),
                    else => {},
                };
            },
            .mouse => |mouse| {
                if (self.help.handleMouse(mouse, self.screen)) return .none;
                if (self.table.handleMouse(mouse, self.table_area)) {
                    self.table.applySort(&self.order);
                    if (mouse.action == .press) self.on_grid = false;
                } else if (self.grid.handleMouse(mouse, self.grid_area)) self.on_grid = true;
            },
            .tick => if (!self.paused) self.advance(),
            else => {},
        }
        return .none;
    }

    fn sortBy(self: *Model, column: usize, descending: bool) void {
        self.table.sort = .{ .column = column, .descending = descending };
        self.table.applySort(&self.order);
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        const buf = frame.buffer;
        self.screen = frame.area;
        const rows = zui.areas(4, frame.area, .vertical, .{ .{ .length = 5 }, .fill, .{ .length = columns.len + 6 }, .{ .length = 1 } }, .{});

        const tiles = zui.areas(4, rows[0], .horizontal, .{ .fill, .fill, .fill, .fill }, .{ .gap = 2 });
        var ready: usize = self.grid.count(.success);
        ready += self.grid.count(.warning);
        self.tile(tiles[0], buf, "Nodes ready", "{d} of {d}", .{ ready, self.nodes.len }, null, &.{});
        self.tile(tiles[1], buf, "CPU", "{d:.0}%", .{self.cpu[history - 1]}, change(&self.cpu), &self.cpu);
        self.tile(tiles[2], buf, "Memory", "{d:.0}%", .{self.memory[history - 1]}, change(&self.memory), &self.memory);
        self.tile(tiles[3], buf, "Requests/s", "{d:.0}", .{self.requests[history - 1]}, null, &self.requests);

        const load = panel(rows[1], buf, " Load ", false);
        (zui.AreaChart{ .datasets = &.{
            .{ .name = "memory", .values = &self.memory, .style = Style.default.withFg(.blue) },
            .{ .name = "cpu", .values = &self.cpu, .style = Style.default.withFg(.cyan) },
        }, .y_axis = .{ .bounds = .{ 0, 100 } }, .y_bounds = .{ 0, 100 }, .legend = true }).render(load, buf);

        const below = zui.areas(2, rows[2], .horizontal, .{ .fill, .{ .length = @min(36, frame.area.width / 3) } }, .{});
        self.table_area = panel(below[0], buf, " Services ", !self.on_grid);
        self.table.render(self.table_area, buf);
        self.grid_area = panel(below[1], buf, " Nodes ", self.on_grid);
        self.grid.focused = self.on_grid;
        self.grid.render(self.grid_area, buf);

        (zui.KeyHints{ .hints = &.{
            .{ .key = "tab", .description = "nodes or services" },                     .{ .key = "s", .description = "sort" },
            .{ .key = "space", .description = if (self.paused) "go on" else "pause" }, .{ .key = "?", .description = "all keys" },
            .{ .key = "q", .description = "quit" },
        } }).render(rows[3], buf);
        if (self.help.is_open) self.help.render(frame.area, buf);
    }

    fn tile(_: *const Model, area: Rect, buf: *zui.Buffer, label: []const u8, comptime fmt: []const u8, args: anytype, rise: ?f64, values: []const f64) void {
        var scratch: [32]u8 = undefined;
        const value = std.fmt.bufPrint(&scratch, fmt, args) catch return;
        (zui.StatTile{ .label = label, .value = value, .change = rise, .rising_is = .neutral, .history = values }).render(area, buf);
    }

    fn panel(area: Rect, buf: *zui.Buffer, title: []const u8, focused: bool) Rect {
        const block: zui.Block = .{ .title = title, .borders = .rounded, .style = if (focused) Style.default.withFg(.cyan) else Style.default.withDim() };
        block.render(area, buf);
        return block.innerArea(area);
    }
};

pub fn main(init: std.process.Init) !void {
    var model: Model = undefined;
    model.init();
    try zui.run(Model, &model, .{ .allocator = init.gpa, .io = init.io, .tick_ms = tick_ms, .mouse = true, .colors = .detect(init.environ_map), .symbols = .detect(init.environ_map) });
}

const testing = std.testing;

test "services sort, and nodes with a problem are found" {
    var model: Model = undefined;
    model.init();
    var h = try zui.testing.Harness(Model).init(testing.allocator, &model, 100, 32);
    defer h.deinit();
    try h.expectVisible("Services");
    // Busiest first.
    for (model.order[0..7], model.order[1..]) |a, b| try testing.expect(@round(model.services[a].load) >= @round(model.services[b].load));
    try h.send("sr");
    for (model.order[0..7], model.order[1..]) |a, b| try testing.expect(model.services[a].requests <= model.services[b].requests + 1);

    model.nodes[30].level = .danger;
    model.nodes[30].detail = "does not answer";
    for (0..30) |i| model.nodes[i].level = .success;
    try h.send("\tn");
    try testing.expectEqual(30, model.grid.selected);
    try h.expectVisible("node-31 does not answer");
    try h.send("?");
    try h.expectVisible("Pause");
    for ([_][2]u16{ .{ 40, 12 }, .{ 5, 3 }, .{ 0, 0 } }) |size| {
        _ = try h.resize(size[0], size[1]);
        h.render();
    }
}
