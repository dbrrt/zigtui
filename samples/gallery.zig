//! Every widget in one app: search for one, use it, and change its options.
//! Run it with `zig build run`. `--screenshot Kanban` prints one as text.

const std = @import("std");
const samples = @import("samples");
const zui = @import("zui");

const Rect = zui.Rect;
const Style = zui.Style;

const sidebar_width = 24;
const options_height = 9;
const max_options = 24;

const themes = [_]struct { name: []const u8, theme: ?zui.Theme }{
    .{ .name = "own colors", .theme = null },
    .{ .name = "dark", .theme = .dark },
    .{ .name = "light", .theme = .light },
    .{ .name = "high contrast", .theme = .high_contrast },
};

const Focus = enum { search, widget, options };

const Model = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    /// What the sample on show keeps. Emptied for the next one.
    arena: std.heap.ArenaAllocator,
    stage: samples.Stage = undefined,
    current: ?usize = null,
    /// Where a sample draws while it handles an event.
    aside: zui.Buffer,

    search: zui.TextInput,
    names: [samples.all.len][]const u8 = undefined,
    found: [samples.all.len]usize = undefined,
    n_found: usize = 0,
    list: zui.List = .{ .items = &.{}, .selected = 0, .focused = true },

    focus: Focus = .search,
    theme: usize = 0,
    fill: bool = false,
    code: ?zui.CodeView = null,
    failed: ?anyerror = null,

    options: zui.PropertyGrid = .{ .properties = &.{}, .name_width = 18 },
    properties: [max_options]zui.Property = undefined,
    numbers: [max_options]i64 = undefined,
    flags: [max_options]bool = undefined,
    choices: [max_options]usize = undefined,

    // Where the last frame drew things, for the mouse.
    list_area: Rect = .{},
    preview: Rect = .{},
    options_area: Rect = .{},

    fn init(gpa: std.mem.Allocator, io: std.Io) !Model {
        return .{ .gpa = gpa, .io = io, .arena = .init(gpa), .aside = try .init(gpa, .{}), .search = .init(gpa) };
    }

    fn deinit(self: *Model) void {
        self.arena.deinit();
        self.aside.deinit();
        self.search.deinit();
    }

    // Finding a widget.

    fn filter(self: *Model) void {
        const query = self.search.text();
        var scores: [samples.all.len]i32 = undefined;
        self.n_found = 0;
        for (samples.all, 0..) |sample, i| {
            const found = zui.fuzzy.match(query, sample.name) orelse continue;
            // The best first, and in the order of the gallery without a query.
            var at = self.n_found;
            while (at > 0 and query.len > 0 and scores[at - 1] < found.score) : (at -= 1) {
                scores[at] = scores[at - 1];
                self.found[at] = self.found[at - 1];
            }
            scores[at] = found.score;
            self.found[at] = i;
            self.n_found += 1;
        }
        for (self.found[0..self.n_found], self.names[0..self.n_found]) |i, *name| name.* = samples.all[i].name;
        self.list.offset = 0;
        self.list.selected = if (self.n_found > 0) 0 else null;
    }

    fn open(self: *Model, index: usize) void {
        if (self.current == index) return;
        _ = self.arena.reset(.retain_capacity);
        self.current = index;
        self.failed = null;
        self.code = null;
        self.options.selected = 0;
        self.options.offset = 0;
        self.stage = .{ .arena = self.arena.allocator(), .io = self.io, .buf = &self.aside, .area = .{}, .name = samples.all[index].name };
    }

    /// With the old text selected, so that typing replaces it.
    fn focusSearch(self: *Model) void {
        self.focus = .search;
        self.search.selectAll();
    }

    fn openSelected(self: *Model) void {
        const selected = self.list.selected orelse return;
        if (selected < self.n_found) self.open(self.found[selected]);
    }

    // Showing it.

    fn runSample(self: *Model, buf: *zui.Buffer, event: ?zui.Event) bool {
        const index = self.current orelse return false;
        if (self.failed != null) return false;
        self.stage.buf = buf;
        self.stage.area = self.preview;
        self.stage.theme = themes[self.theme].theme;
        self.stage.run(samples.all[index], event) catch |err| {
            self.failed = err;
            return false;
        };
        return self.stage.consumed;
    }

    fn sendToWidget(self: *Model, event: zui.Event) bool {
        // Not before it was on screen, where it gets its size.
        if (self.preview.isEmpty() or self.stage.first) return false;
        const covered: Rect = .init(0, 0, self.preview.right(), self.preview.bottom());
        self.aside.resize(covered) catch return false;
        return self.runSample(&self.aside, event);
    }

    // Its options.

    fn readOptions(self: *Model) void {
        const subject = self.stage.subject orelse {
            self.options.properties = &.{};
            return;
        };
        const n = @min(subject.options.len, max_options);
        for (subject.options[0..n], self.properties[0..n], 0..) |option, *property, i| {
            const value = option.get(subject.pointer);
            property.* = .{ .name = option.name, .value = switch (option.kind) {
                .flag => flag: {
                    self.flags[i] = value != 0;
                    break :flag .{ .flag = &self.flags[i] };
                },
                .choice => |names| choice: {
                    self.choices[i] = @intCast(value);
                    break :choice .{ .choice = .{ .selected = &self.choices[i], .options = names } };
                },
                .number => |range| number: {
                    self.numbers[i] = value;
                    break :number .{ .number = .{ .value = &self.numbers[i], .min = range.min, .max = @max(range.max, value) } };
                },
            } };
        }
        self.options.properties = self.properties[0..n];
    }

    fn writeOptions(self: *Model) void {
        const subject = self.stage.subject orelse return;
        for (subject.options[0..self.options.properties.len], 0..) |option, i| {
            const value: i64 = switch (option.kind) {
                .flag => @intFromBool(self.flags[i]),
                .choice => @intCast(self.choices[i]),
                .number => self.numbers[i],
            };
            if (value != option.get(subject.pointer)) option.set(subject.pointer, value);
        }
    }

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| return self.handleKey(key) catch .none,
            .mouse => |mouse| self.handleMouse(mouse),
            .paste => |pasted| if (self.focus == .search) {
                self.search.paste(pasted) catch {};
                self.filter();
                self.openSelected();
            },
            .tick => _ = self.sendToWidget(.tick),
            else => {},
        }
        return .none;
    }

    fn handleKey(self: *Model, key: zui.Key) !zui.Cmd {
        if (key.matches('c', .{ .ctrl = true })) return .quit;
        if (isFunction(key, 2)) {
            self.theme = (self.theme + 1) % themes.len;
        } else if (isFunction(key, 3)) {
            self.toggleCode();
        } else if (isFunction(key, 4)) {
            self.fill = !self.fill;
        } else if (self.code) |*code| {
            if (key.is(.escape)) self.code = null else _ = code.handleKey(key, self.preview);
        } else if (key.is(.tab)) {
            self.focus = switch (self.focus) {
                .search => .widget,
                .widget => if (self.options.properties.len > 0) .options else .search,
                .options => .search,
            };
            if (self.focus == .search) self.focusSearch();
        } else switch (self.focus) {
            .search => {
                if (key.is(.escape)) {
                    if (self.search.text().len == 0) return .quit;
                    self.search.clear();
                    self.filter();
                } else if (key.is(.enter)) {
                    self.focus = .widget;
                } else if (!self.list.handleKey(key) and try self.search.handleKey(key)) self.filter();
                self.openSelected();
            },
            .widget => if (!self.sendToWidget(.{ .key = key }) and key.is(.escape)) {
                self.focusSearch();
            },
            .options => if (try self.options.handleKey(key, self.options_area)) {
                self.writeOptions();
            } else if (key.is(.escape)) {
                self.focusSearch();
            },
        }
        return .none;
    }

    fn handleMouse(self: *Model, mouse: zui.MouseEvent) void {
        if (self.code) |*code| {
            _ = code.handleMouse(mouse, self.preview);
            return;
        }
        if (self.list.handleMouse(mouse, self.list_area)) {
            if (mouse.action == .press) self.focus = .search;
            self.openSelected();
        } else if (self.options.handleMouse(mouse, self.options_area)) {
            if (mouse.action == .press) self.focus = .options;
            self.writeOptions();
        } else {
            if (mouse.action == .press and self.preview.contains(mouse.position())) self.focus = .widget;
            _ = self.sendToWidget(.{ .mouse = mouse });
        }
    }

    fn toggleCode(self: *Model) void {
        const index = self.current orelse return;
        self.code = if (self.code != null) null else .{ .content = samples.source(samples.all[index]), .language = &zui.syntax.zig, .focused = true };
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        const buf = frame.buffer;
        if (self.n_found == 0 and self.search.text().len == 0) {
            self.filter();
            self.openSelected();
        }
        const rows = zui.areas(2, frame.area, .vertical, .{ .fill, .{ .length = 1 } }, .{});
        const columns = zui.areas(2, rows[0], .horizontal, .{ .{ .length = @min(sidebar_width, frame.area.width / 3) }, .fill }, .{});
        self.renderSidebar(columns[0], frame);
        // Drawn first, since it knows the options.
        const wants_options = columns[1].height > options_height + 6;
        const parts = zui.areas(2, columns[1], .vertical, .{ .fill, .{ .length = if (wants_options) options_height else 0 } }, .{});
        self.renderPreview(parts[0], buf);
        self.renderOptions(parts[1], buf);

        (zui.KeyHints{ .hints = &.{
            .{ .key = "Tab", .description = "widget, options, search" },
            .{ .key = "F2", .description = themes[self.theme].name },
            .{ .key = "F3", .description = if (self.code != null) "hide code" else "code" },
            .{ .key = "F4", .description = if (self.fill) "own size" else "fill" },
            .{ .key = "Ctrl+C", .description = "quit" },
        } }).render(rows[1], buf);
    }

    fn box(title: []const u8, focused: bool) zui.Block {
        return .{ .title = title, .borders = .rounded, .style = if (focused) Style.default.withFg(.cyan) else Style.default.withDim() };
    }

    fn renderSidebar(self: *Model, area: Rect, frame: *zui.Frame) void {
        const outer = box(" Widgets ", self.focus == .search);
        outer.render(area, frame.buffer);
        const inside = outer.innerArea(area);
        const field = inside.intersection(.init(inside.x, inside.y, inside.width, 1));
        self.search.focused = self.focus == .search and self.code == null;
        self.search.placeholder = "Type to search";
        self.search.scrollToCursor(field.width);
        self.search.render(field, frame.buffer);
        frame.setCursor(self.search.cursorPosition(field));

        self.list_area = inside.intersection(.init(inside.x, inside.y +| 1, inside.width, inside.height));
        self.list.items = self.names[0..self.n_found];
        self.list.selected_style = Style.default.withReverse();
        self.list.scrollToSelected(self.list_area.height);
        self.list.render(self.list_area, frame.buffer);
        if (self.n_found == 0) (zui.Paragraph{ .content = "Nothing found", .style = Style.default.withDim() }).render(self.list_area, frame.buffer);
    }

    fn renderPreview(self: *Model, area: Rect, buf: *zui.Buffer) void {
        const index = self.current orelse return;
        const sample = samples.all[index];
        var scratch: [64]u8 = undefined;
        const title = std.fmt.bufPrint(&scratch, " {s} ", .{sample.name}) catch "";
        const outer = box(title, self.focus == .widget or self.code != null);
        outer.render(area, buf);
        const inside = outer.innerArea(area);
        if (self.code) |*code| {
            self.preview = inside;
            return code.render(inside, buf);
        }
        self.preview = if (self.fill) inside else zui.centered(inside, sample.size.width, sample.size.height);
        if (self.preview.isEmpty()) return;
        _ = self.runSample(buf, null);
        if (self.failed) |err| {
            buf.fill(inside, " ", .{});
            (zui.Alert{ .title = "This sample stopped", .message = .{ .text = @errorName(err) }, .level = .danger }).render(inside, buf);
        }
    }

    fn renderOptions(self: *Model, area: Rect, buf: *zui.Buffer) void {
        self.readOptions();
        self.options_area = .{};
        if (area.isEmpty()) return;
        const outer = box(" Options ", self.focus == .options);
        outer.render(area, buf);
        self.options_area = outer.innerArea(area);
        self.options.focused = self.focus == .options;
        if (self.options.properties.len == 0) {
            (zui.Paragraph{ .content = "None to change here", .style = Style.default.withDim() }).render(self.options_area, buf);
        } else self.options.render(self.options_area, buf);
    }
};

fn isFunction(key: zui.Key, number: u8) bool {
    return key.code == .f and key.code.f == number;
}

pub fn main(init: std.process.Init) !void {
    var model: Model = try .init(init.gpa, init.io);
    defer model.deinit();
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len > 1 and std.mem.eql(u8, args[1], "--screenshot"))
        return screenshot(init, &model, if (args.len > 2) args[2] else "");
    try zui.run(Model, &model, .{
        .allocator = init.gpa,
        .io = init.io,
        .tick_ms = samples.Stage.tick_ms,
        .mouse = true,
        .paste = true,
        .colors = .detect(init.environ_map),
        .symbols = .detect(init.environ_map),
    });
}

/// Prints one frame, which needs no terminal.
fn screenshot(init: std.process.Init, model: *Model, name: []const u8) !void {
    try model.search.setText(name);
    model.filter();
    model.openSelected();
    var buf: zui.Buffer = try .init(init.gpa, .init(0, 0, 90, 28));
    defer buf.deinit();
    var frame: zui.Frame = .{ .buffer = &buf, .area = buf.area };
    model.view(&frame);
    const shown = try zui.testing.dump(init.gpa, &buf);
    defer init.gpa.free(shown);
    var stdout: std.Io.File.Writer = .init(.stdout(), init.io, &.{});
    try stdout.interface.print("{s}\n", .{shown});
}

const testing = std.testing;
const Harness = zui.testing.Harness(Model);

test "a search opens a widget, which can be used" {
    var model: Model = try .init(testing.allocator, testing.io);
    defer model.deinit();
    var h = try Harness.init(testing.allocator, &model, 90, 28);
    defer h.deinit();
    try h.expectVisible(" Block ");
    try h.send("switc");
    try h.expectVisible("Newsletter");
    try testing.expectEqualStrings("Switch", samples.all[model.current.?].name);
    // Into the widget. Space turns it off, as the options show.
    _ = h.press(.enter);
    try h.expectVisible("on                 [x] on");
    try h.send(" ");
    try h.expectVisible("on                 [ ] off");
}

test "options change the widget" {
    var model: Model = try .init(testing.allocator, testing.io);
    defer model.deinit();
    var h = try Harness.init(testing.allocator, &model, 90, 28);
    defer h.deinit();
    try h.send("gauge");
    try testing.expectEqualStrings("Gauge", samples.all[model.current.?].name);
    try h.expectVisible("Options");
    try h.send("\t\t");
    try testing.expectEqual(.options, model.focus);
    const before = try h.snapshot();
    defer testing.allocator.free(before);
    const subject = model.stage.subject.?;
    const was = subject.options[model.options.selected].get(subject.pointer);
    try h.send(" ");
    _ = h.press(.right);
    try testing.expect(was != subject.options[model.options.selected].get(subject.pointer) or model.options.properties.len == 1);
}

test "every widget opens, also in a small window" {
    var model: Model = try .init(testing.allocator, testing.io);
    defer model.deinit();
    var h = try Harness.init(testing.allocator, &model, 100, 34);
    defer h.deinit();
    for ([_]zui.Size{ .{ .width = 100, .height = 34 }, .{ .width = 30, .height = 10 }, .{ .width = 3, .height = 2 } }) |size| {
        _ = try h.resize(size.width, size.height);
        model.theme = (model.theme + 1) % themes.len;
        for (0..samples.all.len) |i| {
            model.open(i);
            h.render();
            _ = h.tick();
            h.render();
            try testing.expectEqual(null, model.failed);
            try testing.expect(samples.source(samples.all[i]).len > 20);
        }
    }
}

test "the code of a sample, and how to leave" {
    var model: Model = try .init(testing.allocator, testing.io);
    defer model.deinit();
    var h = try Harness.init(testing.allocator, &model, 90, 28);
    defer h.deinit();
    h.render();
    _ = h.press(.{ .f = 3 });
    try h.expectVisible("fn drawBlock(");
    _ = h.press(.escape);
    try h.expectNotVisible("fn drawBlock(");
    // Back in the search, typing starts a new one.
    try h.send("list\t\t\tkanb");
    try testing.expectEqualStrings("kanb", model.search.text());
    _ = h.press(.escape);
    _ = h.press(.escape);
    try h.expectQuit();
}
