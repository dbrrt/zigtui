# QueryParamsBar

`QueryParamsBar`: typed SQL bind-parameter editor (`$1`, `:start_date`,
`:tenant_id`) with active profile selector, type tags, and `NULL` toggle.

![QueryParamsBar](../screenshots/query_params_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQueryParamsBar(s: *Stage) !void {
    try s.widget(zui.db.QueryParamsBar{
        .profile_name = "Bind Params [dinner-rush]",
        .params = &.{
            .{ .placeholder = ":service_date", .param_type = .date_time, .value_repr = "2026-04-20T19:00Z" },
            .{ .placeholder = ":bistro_city", .param_type = .text, .value_repr = "Paris-11e" },
            .{ .placeholder = ":promo_code", .param_type = .text, .value_repr = "", .is_null = true },
        },
    });
}
```

## Reference

From [`src/widget/query_params_bar.zig`](../../src/widget/query_params_bar.zig).

```zig
pub const QueryParamsBar = struct {
    profile_name: []const u8 = "Bind Params [profile: dinner-rush]",
    params: []const SqlBindParamRow = &.{},
    selected: usize = 0,
    edit_requested: ?usize = null,
    show_types: bool = true,
    show_quotes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SQL bind parameters in query",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bound_success_style: Style = Style.default.withFg(.green),
    null_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    key_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn typeTag(t: SqlParamType) []const u8;

    pub fn nullParamCount(self: QueryParamsBar) usize;

    pub fn takeEdit(self: *QueryParamsBar) ?usize;

    pub fn handleKey(self: *QueryParamsBar, key: Key) bool;

    pub fn handleMouse(self: *QueryParamsBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QueryParamsBar, area: Rect, buf: *Buffer) void;
};

pub const SqlParamType = enum {
    text,
    integer,
    date_time,
    uuid,
    boolean,
};

pub const SqlBindParamRow = struct {
    placeholder: []const u8,
    param_type: SqlParamType = .text,
    value_repr: []const u8,
    is_null: bool = false,
};
```
