# ConfigDiffCard

`ConfigDiffCard`: live ConfigMap or environment revision diff highlighting
keys modified, added, or removed since the last workload restart.

![ConfigDiffCard](../screenshots/config_diff_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConfigDiffCard(s: *Stage) !void {
    try s.widget(zui.ops.ConfigDiffCard{
        .config_name = "ConfigMap: oven-tuning",
        .revision_label = "rev 18->19",
        .entries = &.{
            .{ .key = "BROIL_MAX_C", .running_val = "245", .live_val = "265", .change = .modified },
            .{ .key = "STEAM_PULSE_MS", .running_val = "800", .live_val = "650", .change = .modified },
            .{ .key = "SOUS_VIDE_GUARD", .live_val = "strict", .change = .added },
            .{ .key = "LEGACY_SERIAL", .running_val = "/dev/ttyS0", .change = .removed },
        },
    });
}
```

## Reference

From [`src/widget/config_diff_card.zig`](../../src/widget/config_diff_card.zig).

```zig
pub const ConfigDiffCard = struct {
    config_name: []const u8 = "ConfigMap: app-env",
    revision_label: []const u8 = "rev 14->15",
    entries: []const ConfigDiffEntry = &.{},
    selected: usize = 0,
    restart_requested: bool = false,
    show_old_values: bool = true,
    show_revision: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ConfigMap keys",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    removed_danger_style: Style = Style.default.withFg(.red).withBold(),
    modified_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rev_info_style: Style = Style.default.withFg(.cyan),
    unchanged_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn changePrefix(c: ConfigKeyChange) []const u8;

    pub fn driftedKeyCount(self: ConfigDiffCard) usize;

    pub fn takeRestart(self: *ConfigDiffCard) bool;

    pub fn handleKey(self: *ConfigDiffCard, key: Key) bool;

    pub fn handleMouse(self: *ConfigDiffCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConfigDiffCard, area: Rect, buf: *Buffer) void;
};

pub const ConfigKeyChange = enum {
    modified,
    added,
    removed,
    unchanged,
};

pub const ConfigDiffEntry = struct {
    key: []const u8,
    running_val: []const u8 = "",
    live_val: []const u8 = "",
    change: ConfigKeyChange = .modified,
};
```
