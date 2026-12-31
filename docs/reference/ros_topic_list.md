# RosTopicList

`RosTopicList`: ROS2 / DDS robotics pub/sub topics table displaying message
schema, publish frequency `Hz`, bandwidth, QoS profile, and echo preview.

![RosTopicList](../screenshots/ros_topic_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRosTopicList(s: *Stage) !void {
    try s.widget(zui.sys.RosTopicList{
        .domain_title = "Tray-Runner Bot (ROS2 #4)",
        .topics = &.{
            .{ .topic_name = "/tray/odom", .msg_type = "Odom", .pub_hz = 50, .bw_kbs = 28, .echo_sample = "0.7m/s" },
            .{ .topic_name = "/aisle/scan", .msg_type = "Scan", .pub_hz = 15, .bw_kbs = 142, .qos = .best_effort, .echo_sample = "1.4m" },
            .{ .topic_name = "/dock/ir", .msg_type = "Range", .pub_hz = 0, .bw_kbs = 0, .echo_sample = "NONE", .stale = true },
        },
    });
}
```

## Reference

From [`src/widget/ros_topic_list.zig`](../../src/widget/ros_topic_list.zig).

```zig
pub const RosTopicList = struct {
    domain_title: []const u8 = "ROS2 Topics (DDS domain #4)",
    topics: []const RosTopicRow = &.{},
    selected: usize = 0,
    echo_topic_requested: ?usize = null,
    show_qos_bw: bool = true,
    show_echo: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ROS2 pub/sub topics discovered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green).withBold(),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    qos_info_style: Style = Style.default.withFg(.cyan),
    echo_accent_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn qosTag(q: RosQosProfile) []const u8;

    pub fn staleCount(self: RosTopicList) usize;

    pub fn takeEchoTopic(self: *RosTopicList) ?usize;

    pub fn handleKey(self: *RosTopicList, key: Key) bool;

    pub fn handleMouse(self: *RosTopicList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RosTopicList, area: Rect, buf: *Buffer) void;
};

pub const RosQosProfile = enum {
    reliable,
    best_effort,
    transient_local,
};

pub const RosTopicRow = struct {
    topic_name: []const u8,
    msg_type: []const u8,
    pub_hz: u16 = 0,
    bw_kbs: u16 = 0,
    qos: RosQosProfile = .reliable,
    echo_sample: []const u8 = "",
    stale: bool = false,
};
```
