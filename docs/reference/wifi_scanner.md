# WifiScanner

`WifiScanner`: `2.4`/`5`/`6 GHz` Wi-Fi SSID and channel occupancy view
plotting RSSI `dBm` signal bars, channel width (`20..160MHz`), and WPA security.

![WifiScanner](../screenshots/wifi_scanner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWifiScanner(s: *Stage) !void {
    try s.widget(zui.net.WifiScanner{
        .radio_title = "Wi-Fi RF Scan (wlan0)",
        .networks = &.{
            .{ .ssid = "Bistro-POS-6E", .band = .band_6g, .channel = 37, .width_mhz = 160, .rssi_dbm = -46, .security_tag = "WPA3" },
            .{ .ssid = "Cellar-Sensors", .band = .band_5g, .channel = 100, .width_mhz = 40, .rssi_dbm = -61, .security_tag = "WPA3" },
            .{ .ssid = "Patio-Guest", .band = .band_2g4, .channel = 6, .width_mhz = 20, .rssi_dbm = -81, .security_tag = "OWE" },
        },
    });
}
```

## Reference

From [`src/widget/wifi_scanner.zig`](../../src/widget/wifi_scanner.zig).

```zig
pub const WifiScanner = struct {
    radio_title: []const u8 = "Wi-Fi RF Scan (wlan0)",
    weak_rssi_dbm: i16 = -72,
    networks: []const WifiApScanRow = &.{},
    selected: usize = 0,
    join_requested: ?usize = null,
    show_security: bool = true,
    show_width: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Wi-Fi BSSIDs detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    strong_success_style: Style = Style.default.withFg(.green),
    weak_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    band_info_style: Style = Style.default.withFg(.cyan),
    sec_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn bandTag(b: WifiBandKind) []const u8;

    pub fn strongApCount(self: WifiScanner) usize;

    pub fn takeJoin(self: *WifiScanner) ?usize;

    pub fn handleKey(self: *WifiScanner, key: Key) bool;

    pub fn handleMouse(self: *WifiScanner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WifiScanner, area: Rect, buf: *Buffer) void;
};

pub const WifiBandKind = enum {
    band_2g4,
    band_5g,
    band_6g,
};

pub const WifiApScanRow = struct {
    ssid: []const u8,
    band: WifiBandKind = .band_5g,
    channel: u16 = 36,
    width_mhz: u16 = 80,
    rssi_dbm: i16 = -54,
    security_tag: []const u8 = "WPA3",
};
```
