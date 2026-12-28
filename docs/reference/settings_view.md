# SettingsView

`SettingsView`: the settings of an app in sections, with a search over
all of them.

![SettingsView](../screenshots/settings_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSettingsView(s: *Stage) !void {
    const sound = try s.keep(true);
    const volume = try s.keep(@as(i64, 60));
    const theme = try s.keep(@as(usize, 1));
    try s.widget(zui.SettingsView{ .sections = &.{
        .{ .name = "General", .properties = &.{
            .{ .name = "Theme", .value = .{ .choice = .{ .selected = theme, .options = &.{ "Light", "Dark" } } } },
            .{ .name = "Sound", .value = .{ .flag = sound }, .help = "Ring when an order is ready" },
            .{ .name = "Volume", .value = .{ .number = .{ .value = volume, .unit = "%" } } },
        } },
        .{ .name = "Kitchen", .properties = &.{} },
        .{ .name = "Printing", .properties = &.{} },
    }, .part = .settings, .focused = true, .sidebar_width = 11, .grid = .{ .properties = &.{}, .selected = 1, .name_width = 10 } });
}
```

## Reference

From [`src/widget/settings_view.zig`](../../src/widget/settings_view.zig).

```zig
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

    /// Tab goes from the search to the sections and the settings, and `/`
    /// to the search. The rest is for the part that has the focus. Returns
    /// whether the key was consumed, which is false for Tab at the end.
    pub fn handleKey(self: *SettingsView, key: Key, area: Rect) !bool;

    /// A press goes to the part under it. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *SettingsView, event: MouseEvent, area: Rect) bool;

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const SettingsView, area: Rect) ?geometry.Position;

    pub fn render(self: SettingsView, area: Rect, buf: *Buffer) void;
};

pub const SettingsSection = struct {
    name: []const u8,
    properties: []const Property,
};
```
