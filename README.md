<pre align="center">
        _       __        _ 
 ____  (_)___ _/ /___  __(_)
/_  / / / __ `/ __/ / / / / 
 / /_/ / /_/ / /_/ /_/ / /  
/___/_/\__, /\__/\__,_/_/   
      /____/                
</pre>

<p align="center">
<b>Beautiful terminal apps in Zig.</b><br>
612 widgets. Mouse and keyboard. No dependencies.
</p>

<p align="center">
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16.0" src="https://img.shields.io/badge/zig-0.16.0-f7a41d.svg" /></a>
</p>

| | | |
| --- | --- | --- |
| ![AreaChart](docs/screenshots/area_chart.png) | ![Kanban](docs/screenshots/kanban.png) | ![CodeView](docs/screenshots/code_view.png) |
| ![Treemap](docs/screenshots/treemap.png) | ![DataGrid](docs/screenshots/data_grid.png) | ![DialGauge](docs/screenshots/dial_gauge.png) |
| ![Table](docs/screenshots/table.png) | ![ColorPicker](docs/screenshots/color_picker.png) | ![Timeline](docs/screenshots/timeline.png) |

<p align="center"><b><a href="docs/WIDGETS.md">See all 612 widgets</a></b></p>

## Why zigtui

- **Everything included.** Tables, forms, charts, Markdown, code, diffs, logs, dialogs.
- **Fast.** Only the cells that changed are written.
- **Simple.** One struct with `update` and `view`. A widget is a plain value with `render`.
- **Testable.** Run your whole app in a test, without a terminal.
- **Portable.** Linux, macOS and Windows.

## Install

Needs Zig 0.16.0.

```bash
zig fetch --save git+https://github.com/dbrrt/zigtui.git#v1.0.0
```

```zig
// build.zig
const zui = b.dependency("zui", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("zui", zui.module("zui"));
```

## A whole app

```zig
const std = @import("std");
const zui = @import("zui");

const Model = struct {
    count: i64 = 0,

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| {
                if (key.matches('q', .{})) return .quit;
                if (key.is(.up)) self.count += 1;
                if (key.is(.down)) self.count -= 1;
            },
            else => {},
        }
        return .none;
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        var buf: [64]u8 = undefined;
        const line = std.fmt.bufPrint(&buf, "count: {d}", .{self.count}) catch return;

        const block = zui.Block{ .title = " counter ", .borders = .rounded };
        block.render(frame.area, frame.buffer);

        const p = zui.Paragraph{ .content = line, .alignment = .center };
        p.render(block.innerArea(frame.area), frame.buffer);
    }
};

pub fn main(init: std.process.Init) !void {
    var model: Model = .{};
    try zui.run(Model, &model, .{
        .allocator = init.arena.allocator(),
        .io = init.io,
    });
}
```

Clone the repository and run `zig build run` to browse every widget.

## Learn more

[Website](https://dbrrt.github.io/zigtui/) · [Widgets](docs/WIDGETS.md) · [Guide](docs/GUIDE.md) · [Roadmap](docs/ROADMAP.md) · [Known gaps](docs/GAPS.md)
