//! Demo application showing tabs, a list, a table and a text input.
//! Run with `just demo` (or `zig build run`).

const std = @import("std");
const zui = @import("zui");

const menu_items = [_][]const u8{
    "Ramen",      "Tomato Soup", "Hamburgers", "Cheeseburgers",
    "Currywurst", "Okonomiyaki", "Pasta",      "Fillet Mignon",
    "Caviar",     "Just Wine",   "Sushi",      "Pierogi",
    "Falafel",    "Pho",         "Bibimbap",   "Tacos",
};

const stock_rows = [_][]const []const u8{
    &.{ "Ramen", "12", "¥800" },
    &.{ "Pasta", "31", "€9.50" },
    &.{ "Tacos", "0", "$3.00" },
    &.{ "Sushi", "7", "¥1200" },
    &.{ "Pho", "19", "₫45000" },
};

const Tab = enum(usize) { menu = 0, stock = 1, order = 2 };

const Model = struct {
    tabs: zui.Tabs = .{ .titles = &.{ "Menu", "Stock", "Order" } },
    list: zui.List = .{ .items = &menu_items, .selected = 0 },
    table: zui.Table = .{
        .header = &.{ "item", "qty", "price" },
        .rows = &stock_rows,
        .widths = &.{ .fill, .{ .length = 5 }, .{ .length = 8 } },
        .selected = 0,
    },
    input: zui.TextInput,
    spinner: zui.Spinner = .{ .frames = .dot },
    orders: std.ArrayList([]const u8) = .empty,
    allocator: std.mem.Allocator,
    status: []const u8 = "",

    fn init(allocator: std.mem.Allocator) Model {
        return .{ .input = .init(allocator), .allocator = allocator };
    }

    fn currentTab(self: *const Model) Tab {
        return @enumFromInt(self.tabs.selected);
    }

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .tick => self.spinner.tick(),
            .resize => {},
            .key => |key| return self.onKey(key),
        }
        return .none;
    }

    fn onKey(self: *Model, key: zui.Key) zui.Cmd {
        // Ctrl-C always quits, even mid-typing.
        if (key.matches('c', .{ .ctrl = true })) return .quit;

        // On the Order tab the input gets first refusal on every key, so
        // that typing "q" inserts a character instead of quitting.
        if (self.currentTab() == .order) {
            if (self.input.handleKey(key) catch false) return .none;
            if (key.is(.enter)) {
                self.submitOrder();
                return .none;
            }
        } else {
            if (key.matches('q', .{})) return .quit;
        }

        if (key.is(.tab)) {
            if (key.mods.shift) self.tabs.previous() else self.tabs.next();
            self.input.focused = self.currentTab() == .order;
            return .none;
        }
        if (key.is(.escape)) return .quit;

        switch (self.currentTab()) {
            .menu => {
                if (key.is(.up) or key.matches('k', .{})) self.list.selectPrevious();
                if (key.is(.down) or key.matches('j', .{})) self.list.selectNext();
            },
            .stock => {
                if (key.is(.up) or key.matches('k', .{})) self.table.selectPrevious();
                if (key.is(.down) or key.matches('j', .{})) self.table.selectNext();
            },
            .order => {},
        }
        return .none;
    }

    fn submitOrder(self: *Model) void {
        const value = self.input.text();
        if (value.len == 0) {
            self.status = "Type something first";
            return;
        }
        const owned = self.allocator.dupe(u8, value) catch {
            self.status = "Out of memory";
            return;
        };
        self.orders.append(self.allocator, owned) catch {
            self.status = "Out of memory";
            return;
        };
        self.input.clear();
        self.status = "Order added";
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        const buf = frame.buffer;

        var scratch: [512]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&scratch);
        const rows = zui.split(fba.allocator(), frame.area, .vertical, &.{
            .{ .length = 1 }, // tab bar
            .fill, // body
            .{ .length = 1 }, // status
            .{ .length = 1 }, // help
        }) catch return;

        self.tabs.render(rows[0], buf);
        self.renderBody(rows[1], frame);
        self.renderStatus(rows[2], buf);

        const help = zui.Paragraph{
            .content = switch (self.currentTab()) {
                .order => "type to edit · enter to add · tab to switch · ctrl-c to quit",
                else => "j/k or ↑/↓ to move · tab to switch · q to quit",
            },
            .alignment = .center,
            .style = zui.Style.default.withDim(),
        };
        help.render(rows[3], buf);
    }

    fn renderBody(self: *Model, area: zui.Rect, frame: *zui.Frame) void {
        const buf = frame.buffer;
        switch (self.currentTab()) {
            .menu => {
                const block = zui.Block{ .title = " menu ", .borders = .rounded };
                block.render(area, buf);
                var inner = block.innerArea(area);

                // Reserve the last column for the scrollbar.
                const bar = zui.Rect.init(inner.right() -| 1, inner.y, 1, inner.height);
                inner.width -|= 1;

                self.list.scrollToSelected(inner.height);
                self.list.selected_style = zui.Style.default
                    .withBold().withFg(.black).withBg(.cyan);
                self.list.render(inner, buf);

                const scrollbar = zui.Scrollbar{
                    .total = menu_items.len,
                    .offset = self.list.offset,
                };
                scrollbar.render(bar, buf);
            },
            .stock => {
                const block = zui.Block{ .title = " stock ", .borders = .rounded };
                block.render(area, buf);
                const inner = block.innerArea(area);
                self.table.scrollToSelected(inner.height);
                self.table.render(inner, buf);
            },
            .order => self.renderOrderTab(area, frame),
        }
    }

    fn renderOrderTab(self: *Model, area: zui.Rect, frame: *zui.Frame) void {
        const buf = frame.buffer;

        var scratch: [256]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&scratch);
        const parts = zui.split(fba.allocator(), area, .vertical, &.{
            .{ .length = 3 },
            .fill,
        }) catch return;

        const field_block = zui.Block{ .title = " new order ", .borders = .rounded };
        field_block.render(parts[0], buf);
        const field = field_block.innerArea(parts[0]);

        self.input.placeholder = "what would you like?";
        self.input.scrollToCursor(field.width);
        self.input.render(field, buf);
        // Park the terminal cursor in the field so typing feels native.
        frame.setCursor(self.input.cursorPosition(field));

        const list_block = zui.Block{ .title = " placed ", .borders = .rounded };
        list_block.render(parts[1], buf);
        // No selection here, so this is a plain list; `highlight_symbol`
        // would only ever draw on a selected row.
        const placed = zui.List{ .items = self.orders.items, .highlight_symbol = "" };
        placed.render(list_block.innerArea(parts[1]), buf);
    }

    fn renderStatus(self: *Model, area: zui.Rect, buf: *zui.Buffer) void {
        // The spinner shows the event loop is alive.
        self.spinner.label = if (self.status.len > 0) self.status else "idle";
        self.spinner.style = zui.Style.default.withFg(.cyan);
        self.spinner.render(area, buf);
    }
};

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const args = try init.minimal.args.toSlice(allocator);

    // `--screenshot [tab]` renders a single frame as plain text and
    // exits. It needs no TTY, so it works piped or in CI.
    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--screenshot")) {
            const tab = if (args.len > 2) args[2] else "menu";
            return screenshot(allocator, init.io, tab);
        }
    }

    var model = Model.init(allocator);
    try zui.run(Model, &model, .{ .allocator = allocator, .io = init.io });
}

fn screenshot(allocator: std.mem.Allocator, io: std.Io, tab_name: []const u8) !void {
    var model = Model.init(allocator);
    model.tabs.selected = if (std.mem.eql(u8, tab_name, "stock"))
        @intFromEnum(Tab.stock)
    else if (std.mem.eql(u8, tab_name, "order"))
        @intFromEnum(Tab.order)
    else
        @intFromEnum(Tab.menu);
    model.input.focused = model.currentTab() == .order;

    var buffer = try zui.Buffer.init(allocator, zui.Rect.init(0, 0, 54, 14));
    defer buffer.deinit();
    var frame: zui.Frame = .{ .buffer = &buffer, .area = buffer.area };
    model.view(&frame);

    const art = try zui.testing.dump(allocator, &buffer);
    var out_buf: [8 * 1024]u8 = undefined;
    var stdout: std.Io.File.Writer = .init(.stdout(), io, &out_buf);
    try stdout.interface.print("{s}\n", .{art});
    try stdout.interface.flush();
}

// ---------------------------------------------------------------------
// Tests: the whole app is driven through the harness, no terminal needed.
// ---------------------------------------------------------------------

const testing = std.testing;
const Harness = zui.testing.Harness(Model);

fn harness(model: *Model) !Harness {
    return Harness.init(testing.allocator, model, 46, 14);
}

test "the menu tab lists items and moves the selection" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.expectVisible("Ramen");
    try h.send("jj");
    try testing.expectEqual(@as(?usize, 2), model.list.selected);
    // Moving up past the top clamps rather than wrapping.
    try h.send("kkkk");
    try testing.expectEqual(@as(?usize, 0), model.list.selected);
}

test "tab key cycles between tabs" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.expectVisible("Ramen");
    try h.send("\t");
    try h.expectVisible("price"); // stock table header
    // "Ramen" is a stock row too, so assert on a menu-only item.
    try h.expectNotVisible("Okonomiyaki");
    try h.send("\t");
    try h.expectVisible("new order");
}

test "typing on the order tab inserts text instead of quitting" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\t"); // to the Order tab
    try h.send("quiche");
    try h.expectStillRunning();
    try testing.expectEqualStrings("quiche", model.input.text());
    try h.expectVisible("quiche");
}

test "enter submits an order and clears the field" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();
    // Defers run last-declared-first, so the element frees must be
    // declared after the list teardown to run before it.
    defer model.orders.deinit(testing.allocator);
    defer for (model.orders.items) |o| testing.allocator.free(o);

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\tsushi\r");
    try testing.expectEqual(@as(usize, 1), model.orders.items.len);
    try testing.expectEqualStrings("sushi", model.orders.items[0]);
    try testing.expectEqualStrings("", model.input.text());
    try h.expectVisible("sushi");
    try h.expectVisible("Order added");
}

test "the cursor sits in the input only on the order tab" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.expectCursor(null);
    try h.send("\t\tab");
    // One column in for the block border, plus the two typed characters.
    try h.expectCursor(.{ .x = 3, .y = 2 });
}

test "ctrl-c quits from any tab, including mid-typing" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\thello");
    try h.expectStillRunning();
    _ = h.pressWith(.{ .char = 'c' }, .{ .ctrl = true });
    try h.expectQuit();
}

test "q quits from the menu tab but not the order tab" {
    var menu_model = Model.init(testing.allocator);
    defer menu_model.input.deinit();
    var menu_h = try harness(&menu_model);
    defer menu_h.deinit();

    try menu_h.send("q");
    try menu_h.expectQuit();

    var order_model = Model.init(testing.allocator);
    defer order_model.input.deinit();
    var order_h = try harness(&order_model);
    defer order_h.deinit();

    try order_h.send("\t\tq");
    try order_h.expectStillRunning();
    try testing.expectEqualStrings("q", order_model.input.text());
}

test "the spinner advances on tick events" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();

    var h = try harness(&model);
    defer h.deinit();

    const first = model.spinner.currentFrame();
    _ = h.tick();
    try testing.expect(!std.mem.eql(u8, first, model.spinner.currentFrame()));
}

test "the app still renders in a very small terminal" {
    var model = Model.init(testing.allocator);
    defer model.input.deinit();

    var h = try Harness.init(testing.allocator, &model, 8, 4);
    defer h.deinit();

    // Mostly a check that nothing panics or writes out of bounds.
    h.render();
    _ = try h.resize(1, 1);
    h.render();
}
