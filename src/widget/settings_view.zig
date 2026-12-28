//! `SettingsView`: the settings of an app in sections, with a search over
//! all of them.

const Filter = @import("../filter.zig").Filter;
const property_grid = @import("property_grid.zig");
const Property = property_grid.Property;
const PropertyGrid = property_grid.PropertyGrid;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const SettingsSection = struct {
    name: []const u8,
    properties: []const Property,
};

pub const SettingsView = struct {
    sections: []const SettingsSection,
    section: usize = 0,
    /// Finds settings by name or help, in every section.
    query: Filter = .{},
    part: Part = .sections,
    focused: bool = false,
    /// Where the settings are, and how they look. Its own are not used.
    grid: PropertyGrid = .{ .properties = &.{} },
    placeholder: []const u8 = "Search settings",
    sidebar_width: u16 = 16,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    active_style: Style = Style.default.withBold(),
    placeholder_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    pub const Part = enum { search, sections, settings };

    /// Settings that a search can show.
    pub const max_found = 64;

    fn searching(self: *const SettingsView) bool {
        return self.query.len > 0;
    }

    /// The settings to show now. `storage` holds what a search found, each
    /// section with its heading.
    fn shown(self: *const SettingsView, storage: *[max_found]Property) []const Property {
        if (!self.searching()) return if (self.section < self.sections.len) self.sections[self.section].properties else &.{};
        var n: usize = 0;
        for (self.sections) |section| {
            var has_heading = false;
            for (section.properties) |property| {
                if (property.value == .heading) continue;
                if (!self.query.matches(property.name) and !self.query.matches(property.help)) continue;
                const needed: usize = if (has_heading) 1 else 2;
                if (n + needed > max_found) return storage[0..n];
                if (!has_heading) {
                    storage[n] = .{ .name = section.name, .value = .heading };
                    n += 1;
                    has_heading = true;
                }
                storage[n] = property;
                n += 1;
            }
        }
        return storage[0..n];
    }

    const Areas = struct { search: Rect, sections: Rect, divider: Rect, settings: Rect };

    fn areas(self: *const SettingsView, area: Rect) Areas {
        const top = @min(area.height, 2);
        const below: Rect = .init(area.x, area.y + top, area.width, area.height - top);
        const search: Rect = .init(area.x, area.y, area.width, @min(area.height, 1));
        const side = if (self.searching()) 0 else @min(self.sidebar_width, area.width / 3);
        if (side == 0) return .{ .search = search, .sections = .{}, .divider = .{}, .settings = below };
        return .{
            .search = search,
            .sections = .init(below.x, below.y, side, below.height),
            .divider = .init(below.x + side, below.y, 1, below.height),
            .settings = .init(below.x + side + 2, below.y, below.width -| (side + 2), below.height),
        };
    }

    fn setSection(self: *SettingsView, index: usize) void {
        if (index == self.section) return;
        self.section = index;
        self.resetGrid();
    }

    fn resetGrid(self: *SettingsView) void {
        self.grid.selected = 0;
        self.grid.offset = 0;
        self.grid.editing = false;
    }

    /// Tab goes from the search to the sections and the settings, and `/`
    /// to the search. The rest is for the part that has the focus. Returns
    /// whether the key was consumed, which is false for Tab at the end.
    pub fn handleKey(self: *SettingsView, key: Key, area: Rect) !bool {
        if (!self.focused) return false;
        if (self.part == .sections and self.searching()) self.part = .settings;
        var storage: [max_found]Property = undefined;
        if (self.part == .settings) {
            var grid = self.grid;
            grid.focused = true;
            grid.properties = self.shown(&storage);
            const consumed = try grid.handleKey(key, self.areas(area).settings);
            self.keepGrid(grid);
            if (consumed) return true;
        }
        if (key.is(.tab)) {
            self.part = if (key.mods.shift) switch (self.part) {
                .search => return false,
                .sections => .search,
                .settings => if (self.searching()) .search else .sections,
            } else switch (self.part) {
                .search => if (self.searching()) .settings else .sections,
                .sections => .settings,
                .settings => return false,
            };
            return true;
        }
        if (self.part != .search and key.matches('/', .{})) {
            self.part = .search;
            return true;
        }
        switch (self.part) {
            .search => {
                if (key.is(.escape) and self.searching()) {
                    self.query.clear();
                } else if (key.is(.enter) or key.is(.down)) {
                    self.part = if (self.searching()) .settings else .sections;
                    return true;
                } else if (!self.query.handleKey(key)) return false;
                self.resetGrid();
            },
            .sections => switch (key.code) {
                .up => self.setSection(self.section -| 1),
                .down => self.setSection(@min(self.section +| 1, self.sections.len -| 1)),
                .home => self.setSection(0),
                .end => self.setSection(self.sections.len -| 1),
                .right, .enter => self.part = .settings,
                else => return false,
            },
            .settings => {
                if (!key.is(.escape)) return false;
                if (self.searching()) {
                    self.query.clear();
                    self.resetGrid();
                }
                self.part = .sections;
            },
        }
        return true;
    }

    /// Takes the place in the grid, not the settings: those of a search
    /// live on the stack.
    fn keepGrid(self: *SettingsView, grid: PropertyGrid) void {
        self.grid.selected = grid.selected;
        self.grid.offset = grid.offset;
        self.grid.editing = grid.editing;
    }

    /// A press goes to the part under it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *SettingsView, event: MouseEvent, area: Rect) bool {
        const at = self.areas(area);
        const pos = event.position();
        if (at.settings.contains(pos)) {
            var storage: [max_found]Property = undefined;
            var grid = self.grid;
            grid.properties = self.shown(&storage);
            const consumed = grid.handleMouse(event, at.settings);
            self.keepGrid(grid);
            if (consumed and event.action == .press) self.part = .settings;
            return consumed;
        }
        if (!event.isLeft(.press)) return false;
        if (at.search.contains(pos)) {
            self.part = .search;
            return true;
        }
        if (!at.sections.contains(pos) or event.row - at.sections.y >= self.sections.len) return false;
        self.part = .sections;
        self.setSection(event.row - at.sections.y);
        return true;
    }

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const SettingsView, area: Rect) ?geometry.Position {
        if (!self.focused) return null;
        const at = self.areas(area);
        if (self.part == .search) {
            if (at.search.width < 3) return null;
            return .{ .x = @min(at.search.x + 2 + text.width(self.query.text()), at.search.right() - 1), .y = at.search.y };
        }
        if (self.part != .settings) return null;
        var storage: [max_found]Property = undefined;
        var grid = self.grid;
        grid.focused = true;
        grid.properties = self.shown(&storage);
        return grid.cursorPosition(at.settings);
    }

    pub fn render(self: SettingsView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const at = self.areas(area);
        const on_search = self.focused and self.part == .search;
        const x = buf.setString(at.search.x, at.search.y, "/ ", at.search.width, if (on_search) self.active_style else self.placeholder_style);
        const rest: Rect = .init(x, at.search.y, at.search.right() - x, 1);
        if (self.searching()) {
            (Content{ .text = self.query.text() }).draw(rest, buf, self.style, .left, "…");
        } else (Content{ .text = self.placeholder }).draw(rest, buf, self.placeholder_style, .left, "…");

        for (self.sections[0..@min(self.sections.len, at.sections.height)], 0..) |section, i| {
            const row: Rect = .init(at.sections.x, at.sections.y + @as(u16, @intCast(i)), at.sections.width, 1);
            const here = i == self.section;
            const st = if (!here) self.style else if (self.focused and self.part == .sections) self.selected_style.over(self.style) else self.active_style.over(self.style);
            if (here) buf.fill(row, " ", st);
            (Content{ .text = section.name }).draw(row, buf, st, .left, "…");
        }
        buf.fill(at.divider, "│", self.border_style);

        var storage: [max_found]Property = undefined;
        var grid = self.grid;
        grid.properties = self.shown(&storage);
        grid.focused = self.focused and self.part == .settings;
        if (grid.properties.len == 0) {
            (Content{ .text = "No settings found" }).draw(at.settings, buf, self.placeholder_style, .left, "…");
        } else grid.render(at.settings, buf);
    }
};

test "settings by section, and by search in all of them" {
    const testing = std.testing;
    var sound = false;
    var size: i64 = 12;
    var settings: SettingsView = .{
        .sections = &.{
            .{ .name = "General", .properties = &.{.{ .name = "Sound", .value = .{ .flag = &sound } }} },
            .{ .name = "Looks", .properties = &.{ .{ .name = "Text", .value = .heading }, .{ .name = "Font size", .value = .{ .number = .{ .value = &size } }, .help = "In points" } } },
        },
        .sidebar_width = 8,
        .grid = .{ .properties = &.{}, .name_width = 9 },
        .focused = true,
    };
    const area: Rect = .init(0, 0, 32, 5);
    const expectRender = @import("../testing.zig").expectRender;
    try expectRender(testing.allocator, 32, 5, settings,
        \\/ Search settings
        \\
        \\General │ Sound     [ ] off
        \\Looks   │
        \\        │
    );
    for ([_]Key.Code{ .down, .enter, .right }) |code| try testing.expect(try settings.handleKey(.{ .code = code }, area));
    try testing.expectEqual(13, size);
    for ([_]Key.Code{ .{ .char = '/' }, .{ .char = 'S' }, .{ .char = 'o' }, .enter, .{ .char = ' ' } }) |code| try testing.expect(try settings.handleKey(.{ .code = code }, area));
    try testing.expect(sound);
    try expectRender(testing.allocator, 32, 5, settings,
        \\/ So
        \\
        \\General
        \\Sound     [x] on
    );
    try testing.expectEqual(0, settings.grid.properties.len);
    try testing.expect(try settings.handleKey(.{ .code = .escape }, area));
    try testing.expect(settings.handleMouse(.{ .col = 2, .row = 2, .button = .left, .action = .press }, area));
    try testing.expectEqual(0, settings.section);
    for (0..20) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        settings.render(buf.area, &buf);
    };
}
