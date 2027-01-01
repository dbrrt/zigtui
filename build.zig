const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The library itself, exposed to consumers as `@import("zui")`.
    const mod = b.addModule("zui", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    // One sample per widget, for the gallery, the tests and the docs.
    const samples = b.createModule(.{
        .root_source_file = b.path("samples/samples.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "zui", .module = mod },
        },
    });

    // The widget gallery, started with `zig build run`.
    const exe = b.addExecutable(.{
        .name = "zui",
        .root_module = b.createModule(.{
            .root_source_file = b.path("samples/gallery.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zui", .module = mod },
                .{ .name = "samples", .module = samples },
            },
        }),
    });
    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_cmd.addArgs(args);

    const run_step = b.step("run", "Browse all widgets");
    run_step.dependOn(&run_cmd.step);

    // A test executable covers one module at a time, hence two of them:
    // one for the library, one for the gallery.
    const mod_tests = b.addTest(.{ .root_module = mod });
    const exe_tests = b.addTest(.{ .root_module = exe.root_module });

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&b.addRunArtifact(mod_tests).step);
    test_step.dependOn(&b.addRunArtifact(exe_tests).step);

    // Every widget is documented and has a screenshot.
    const coverage = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/coverage.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zui", .module = mod },
            },
        }),
    });
    coverage.root_module.addAnonymousImport("gallery", .{ .root_source_file = b.path("docs/WIDGETS.md") });
    const run_coverage = b.addRunArtifact(coverage);
    run_coverage.setCwd(b.path("."));
    // It looks at files the build system does not know about.
    run_coverage.has_side_effects = true;
    test_step.dependOn(&run_coverage.step);

    // Any size and any input, for every widget.
    const fuzz_test = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/fuzz_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zui", .module = mod },
                .{ .name = "samples", .module = samples },
            },
        }),
    });
    test_step.dependOn(&b.addRunArtifact(fuzz_test).step);

    const unicode_test = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/unicode_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zui", .module = mod },
            },
        }),
    });
    test_step.dependOn(&b.addRunArtifact(unicode_test).step);

    const bidi_test = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/bidi_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zui", .module = mod },
            },
        }),
    });
    test_step.dependOn(&b.addRunArtifact(bidi_test).step);

    // `zig build example-install` runs examples/install.zig.
    const examples = [_][]const u8{ "install", "restaurant", "log_viewer", "file_manager", "cluster", "vscode" };
    for (examples) |name| {
        const example = b.addExecutable(.{
            .name = name,
            .root_module = b.createModule(.{
                .root_source_file = b.path(b.fmt("examples/{s}.zig", .{name})),
                .target = target,
                .optimize = optimize,
                .imports = &.{
                    .{ .name = "zui", .module = mod },
                },
            }),
        });
        const run_example = b.addRunArtifact(example);
        if (b.args) |args| run_example.addArgs(args);
        b.step(b.fmt("example-{s}", .{name}), b.fmt("Run examples/{s}.zig", .{name})).dependOn(&run_example.step);
        test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = example.root_module })).step);
        b.getInstallStep().dependOn(&example.step);
    }

    // Headless widget frames for the screenshots in the docs.
    const shots = b.addExecutable(.{
        .name = "widget-shots",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/widget_shots.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zui", .module = mod },
                .{ .name = "samples", .module = samples },
            },
        }),
    });
    const shots_cmd = b.addRunArtifact(shots);
    const shots_step = b.step("screenshots", "Dump widget frames as JSON");
    shots_step.dependOn(&shots_cmd.step);

    // One page per widget in docs/reference.
    const reference = b.addExecutable(.{
        .name = "reference",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/reference.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "samples", .module = samples }},
        }),
    });
    const run_reference = b.addRunArtifact(reference);
    run_reference.setCwd(b.path("."));
    run_reference.has_side_effects = true;
    b.step("reference", "Write docs/reference").dependOn(&run_reference.step);
    const reference_test = b.addRunArtifact(b.addTest(.{ .root_module = reference.root_module }));
    reference_test.setCwd(b.path("."));
    reference_test.has_side_effects = true;
    test_step.dependOn(&reference_test.step);

    // Everything else, as a website made by the compiler.
    const library = b.addLibrary(.{ .name = "zui", .root_module = mod });
    const install_docs = b.addInstallDirectory(.{ .source_dir = library.getEmittedDocs(), .install_dir = .prefix, .install_subdir = "docs" });
    b.step("docs", "Write the reference of the whole library to zig-out/docs").dependOn(&install_docs.step);

    // The catalog and that reference together, for GitHub Pages.
    const site = b.addExecutable(.{
        .name = "site",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/site.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "samples", .module = samples }},
        }),
    });
    const run_site = b.addRunArtifact(site);
    run_site.setCwd(b.path("."));
    run_site.has_side_effects = true;
    run_site.addArg(b.getInstallPath(.prefix, "site"));
    run_site.addDirectoryArg(library.getEmittedDocs());
    b.step("site", "Write the website to zig-out/site").dependOn(&run_site.step);
    const site_test = b.addRunArtifact(b.addTest(.{ .root_module = site.root_module }));
    site_test.setCwd(b.path("."));
    site_test.has_side_effects = true;
    test_step.dependOn(&site_test.step);

    // The docs of the website, as a folder that OpenMint reads.
    const openmint = b.addExecutable(.{
        .name = "openmint-docs",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/openmint.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "samples", .module = samples }},
        }),
    });
    const run_openmint = b.addRunArtifact(openmint);
    run_openmint.setCwd(b.path("."));
    run_openmint.has_side_effects = true;
    run_openmint.addArg(b.getInstallPath(.prefix, "openmint"));
    b.step("openmint", "Write the docs for OpenMint to zig-out/openmint").dependOn(&run_openmint.step);
    const openmint_test = b.addRunArtifact(b.addTest(.{ .root_module = openmint.root_module }));
    openmint_test.setCwd(b.path("."));
    openmint_test.has_side_effects = true;
    test_step.dependOn(&openmint_test.step);

    // Optimized whatever the build is, or the times say little. The fast
    // mode takes a minute to compile, and gives nearly the same times.
    const fast = b.createModule(.{ .root_source_file = b.path("src/root.zig"), .target = target, .optimize = .ReleaseSmall });
    const bench = b.addExecutable(.{
        .name = "bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/bench.zig"),
            .target = target,
            .optimize = .ReleaseSmall,
            .imports = &.{
                .{ .name = "zui", .module = fast },
                .{ .name = "samples", .module = b.createModule(.{
                    .root_source_file = b.path("samples/samples.zig"),
                    .target = target,
                    .optimize = .ReleaseSmall,
                    .imports = &.{.{ .name = "zui", .module = fast }},
                }) },
            },
        }),
    });
    const bench_step = b.step("bench", "Bytes and time per frame, for every widget");
    bench_step.dependOn(&b.addRunArtifact(bench).step);
}
