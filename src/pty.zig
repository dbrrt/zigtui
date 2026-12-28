//! Runs a program in a terminal of its own, for `Emulator` to show.
//!
//! Works on Linux and macOS. Elsewhere `spawn` returns `error.Unsupported`.

const std = @import("std");
const builtin = @import("builtin");
const Emulator = @import("emulator.zig").Emulator;
const geometry = @import("geometry.zig");

const posix = std.posix;
const sys = posix.system;
const Size = geometry.Size;

pub const PtyOptions = struct {
    /// The program and its arguments. One without a slash is looked up in
    /// `PATH`.
    argv: [:null]const ?[*:0]const u8,
    /// As `main` gets it, in `init.minimal.environ`. `TERM` is set for the
    /// program.
    environ: std.process.Environ,
    size: Size,
    /// The directory to start in, or the current one.
    cwd: ?[*:0]const u8 = null,
};

pub const PtyError = error{ Unsupported, SystemResources };

pub const Pty = switch (builtin.os.tag) {
    .linux, .macos => PosixPty,
    else => NoPty,
};

const NoPty = struct {
    /// Set when the program has ended.
    exit_code: ?u8 = null,

    pub fn spawn(_: PtyOptions) PtyError!NoPty {
        return error.Unsupported;
    }

    pub fn deinit(_: *NoPty) void {}

    pub fn resize(_: *NoPty, _: Size) void {}

    pub fn wait(_: *const NoPty, _: u31) bool {
        return false;
    }

    pub fn pump(_: *NoPty, _: *Emulator) bool {
        return false;
    }
};

const PosixPty = struct {
    master: posix.fd_t,
    pid: posix.pid_t,
    /// Set when the program has ended. One that a signal ended has 128 and
    /// the signal, as in a shell.
    exit_code: ?u8 = null,

    pub fn spawn(options: PtyOptions) PtyError!PosixPty {
        const master = open("/dev/ptmx") orelse return error.SystemResources;
        errdefer _ = sys.close(master);
        var name: [128]u8 = @splat(0);
        const slave_path = try unlock(master, &name);
        const slave = open(slave_path) orelse return error.SystemResources;
        defer _ = sys.close(slave);
        setSize(master, options.size);
        // Reads and writes here must not hold up the caller.
        const flags: u32 = @bitCast(posix.O{ .ACCMODE = .RDWR, .NONBLOCK = true });
        _ = sys.fcntl(master, posix.F.SETFL, @as(usize, flags));

        const rc = sys.fork();
        if (posix.errno(rc) != .SUCCESS) return error.SystemResources;
        if (rc == 0) runChild(slave, options);
        return .{ .master = master, .pid = @intCast(rc) };
    }

    fn open(path: [*:0]const u8) ?posix.fd_t {
        const rc = sys.open(path, .{ .ACCMODE = .RDWR, .NOCTTY = true, .CLOEXEC = true }, @as(posix.mode_t, 0));
        return if (posix.errno(rc) == .SUCCESS) @intCast(rc) else null;
    }

    /// Lets the other side be opened, and returns its path.
    fn unlock(master: posix.fd_t, name: *[128]u8) PtyError![*:0]const u8 {
        if (builtin.os.tag == .macos) {
            // What grantpt, unlockpt and ptsname do.
            const grant = 0x20007454;
            const unlock_it = 0x20007452;
            const get_name = 0x40807453;
            if (!control(master, grant, 0) or !control(master, unlock_it, 0) or !control(master, get_name, @intFromPtr(name))) return error.SystemResources;
            name[name.len - 1] = 0;
            return @ptrCast(name);
        }
        var locked: c_int = 0;
        var number: c_uint = 0;
        if (!control(master, posix.T.IOCSPTLCK, @intFromPtr(&locked)) or !control(master, posix.T.IOCGPTN, @intFromPtr(&number))) return error.SystemResources;
        return std.fmt.bufPrintSentinel(name, "/dev/pts/{d}", .{number}, 0) catch unreachable;
    }

    fn control(fd: posix.fd_t, request: u32, argument: usize) bool {
        const rc = if (builtin.link_libc or builtin.os.tag == .macos)
            sys.ioctl(fd, @bitCast(request), argument)
        else
            sys.ioctl(fd, request, argument);
        return posix.errno(rc) == .SUCCESS;
    }

    // The standard library does not have these two for macOS.
    const set_size = if (builtin.os.tag == .macos) 0x80087467 else posix.T.IOCSWINSZ;
    const set_terminal = if (builtin.os.tag == .macos) 0x20007461 else posix.T.IOCSCTTY;

    fn setSize(fd: posix.fd_t, size: Size) void {
        var ws: posix.winsize = .{ .row = size.height, .col = size.width, .xpixel = 0, .ypixel = 0 };
        _ = control(fd, set_size, @intFromPtr(&ws));
    }

    /// Between fork and exec only system calls are safe: another thread may
    /// have held any lock.
    fn runChild(slave: posix.fd_t, options: PtyOptions) noreturn {
        _ = sys.setsid();
        _ = control(slave, set_terminal, 0);
        for (0..3) |fd| _ = sys.dup2(slave, @intCast(fd));
        const none = posix.sigemptyset();
        posix.sigprocmask(posix.SIG.SETMASK, &none, null);
        const ready = if (options.cwd) |cwd| posix.errno(sys.chdir(cwd)) == .SUCCESS else true;
        if (ready) exec(options);
        exitChild(127);
    }

    fn exitChild(code: u8) noreturn {
        if (builtin.os.tag == .linux) std.os.linux.exit_group(code) else std.c._exit(code);
    }

    fn exec(options: PtyOptions) void {
        var env: [1024:null]?[*:0]const u8 = @splat(null);
        env[0] = "TERM=xterm-256color";
        var n: usize = 1;
        var path: []const u8 = "/usr/local/bin:/usr/bin:/bin";
        for (options.environ.block.slice) |entry| {
            const variable = std.mem.span(entry orelse continue);
            if (std.mem.startsWith(u8, variable, "TERM=")) continue;
            if (std.mem.startsWith(u8, variable, "PATH=")) path = variable[5..];
            if (n == env.len) break;
            env[n] = entry;
            n += 1;
        }
        const program = options.argv[0] orelse return;
        const name = std.mem.span(program);
        if (std.mem.indexOfScalar(u8, name, '/') != null) {
            _ = sys.execve(program, options.argv.ptr, &env);
            return;
        }
        var dirs = std.mem.splitScalar(u8, path, ':');
        while (dirs.next()) |dir| {
            var full: [4096]u8 = undefined;
            const at = std.fmt.bufPrintSentinel(&full, "{s}/{s}", .{ if (dir.len == 0) "." else dir, name }, 0) catch continue;
            _ = sys.execve(at.ptr, options.argv.ptr, &env);
        }
    }

    /// Ends the program, if it still runs. One that does not stop when its
    /// terminal goes away is killed after a moment.
    pub fn deinit(self: *PosixPty) void {
        _ = sys.close(self.master);
        for (0..20) |_| {
            if (self.exit_code != null or self.reap()) break;
            pause(10);
        } else {
            posix.kill(self.pid, .KILL) catch {};
            while (!self.reap()) pause(1);
        }
        self.* = undefined;
    }

    fn pause(ms: i32) void {
        // Nothing to watch, only the timeout.
        var none = [_]posix.pollfd{.{ .fd = -1, .events = 0, .revents = 0 }};
        _ = posix.poll(&none, ms) catch {};
    }

    fn reap(self: *PosixPty) bool {
        var status: if (builtin.link_libc or builtin.os.tag == .macos) c_int else u32 = 0;
        const rc = sys.waitpid(self.pid, &status, posix.W.NOHANG);
        switch (posix.errno(rc)) {
            .SUCCESS => if (rc == 0) return false,
            .INTR => return false,
            // Someone else collected it.
            else => {
                self.exit_code = 0;
                return true;
            },
        }
        const s: u32 = @bitCast(status);
        self.exit_code = if (s & 0x7f == 0) @truncate(s >> 8) else 128 + @as(u8, @truncate(s & 0x7f));
        return true;
    }

    /// Tells the program the new size of its screen.
    pub fn resize(self: *PosixPty, size: Size) void {
        setSize(self.master, size);
    }

    /// Waits until the program wrote something or ended. For a background
    /// task: use a short timeout, since quitting waits for the task.
    pub fn wait(self: *const PosixPty, timeout_ms: u31) bool {
        var fds = [_]posix.pollfd{.{ .fd = self.master, .events = posix.POLL.IN, .revents = 0 }};
        if ((posix.poll(&fds, timeout_ms) catch return false) == 0) return false;
        // A program can close its terminal before it ends. From then on
        // poll returns at once, and callers in a loop would never rest.
        if (fds[0].revents & posix.POLL.IN == 0) pause(@min(timeout_ms, 10));
        return true;
    }

    /// Moves what is there in both directions, without waiting. Returns
    /// whether something changed. Call it on each tick, or when `wait`
    /// returns true.
    pub fn pump(self: *PosixPty, emulator: *Emulator) bool {
        if (self.exit_code != null) return false;
        const ended = self.reap();
        var changed = ended;
        var out: [4096]u8 = undefined;
        // A program that never stops writing must not take over.
        for (0..64) |_| {
            self.flush(emulator);
            const rc = sys.read(self.master, &out, out.len);
            switch (posix.errno(rc)) {
                .SUCCESS => {},
                .INTR => continue,
                else => break,
            }
            const n: usize = @intCast(rc);
            if (n == 0) break;
            emulator.write(out[0..n]);
            changed = true;
        }
        self.flush(emulator);
        return changed;
    }

    fn flush(self: *PosixPty, emulator: *Emulator) void {
        const bytes = emulator.pending();
        if (bytes.len == 0) return;
        const rc = sys.write(self.master, bytes.ptr, bytes.len);
        if (posix.errno(rc) == .SUCCESS) emulator.sent(@intCast(rc));
    }
};

test "a program runs in its own terminal" {
    if (Pty == NoPty) return error.SkipZigTest;
    const testing = std.testing;
    var cells: [40 * 20]@import("buffer.zig").Cell = undefined;
    var term: Emulator = .init(&cells, 40, .{ .width = 30, .height = 5 });
    const argv = [_:null]?[*:0]const u8{ "sh", "-c", "stty size; echo $TERM; read x; echo got $x; exit 3" };
    var pty: Pty = try .spawn(.{ .argv = &argv, .environ = testing.environ, .size = term.size });
    defer pty.deinit();
    _ = term.send("tea\r");
    for (0..200) |_| {
        _ = pty.wait(50);
        _ = pty.pump(&term);
        if (pty.exit_code != null) break;
    }
    try testing.expectEqual(3, pty.exit_code);
    var seen: [400]u8 = undefined;
    var w: std.Io.Writer = .fixed(&seen);
    for (0..term.size.height) |y| for (term.row(term.top + y)[0..term.size.width]) |*cell| try w.writeAll(cell.bytes());
    for ([_][]const u8{ "5 30", "xterm-256color", "got tea" }) |wanted| try testing.expect(std.mem.indexOf(u8, w.buffered(), wanted) != null);
}

test "a program that does not stop is ended" {
    if (Pty == NoPty) return error.SkipZigTest;
    const argv = [_:null]?[*:0]const u8{ "/bin/sh", "-c", "trap '' HUP; while :; do sleep 0.05; done" };
    var pty: Pty = try .spawn(.{ .argv = &argv, .environ = std.testing.environ, .size = .{ .width = 10, .height = 2 } });
    try std.testing.expectEqual(null, pty.exit_code);
    pty.deinit();
}

test "waiting takes time after a program closed its terminal" {
    if (Pty == NoPty) return error.SkipZigTest;
    var cells: [20]@import("buffer.zig").Cell = undefined;
    var term: Emulator = .init(&cells, 10, .{ .width = 10, .height = 2 });
    const argv = [_:null]?[*:0]const u8{ "/bin/sh", "-c", "exec <&- >&- 2>&-; sleep 0.2; exit 3" };
    var pty: Pty = try .spawn(.{ .argv = &argv, .environ = std.testing.environ, .size = term.size });
    defer pty.deinit();
    for (0..500) |_| {
        _ = pty.wait(50);
        _ = pty.pump(&term);
        if (pty.exit_code != null) break;
    }
    try std.testing.expectEqual(3, pty.exit_code);
}
