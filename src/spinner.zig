//! Spinner component — an animated spinner for terminal UIs.
//!
//! Unlike the Go original which requires a ticker command, this implementation
//! determines the current frame from elapsed wall-clock time, so no tick
//! messages are necessary. Simply call `start()` once and `view()` each render.
//!
//! Example:
//!
//!   var sp = spinner.Model.init(spinner.dot);
//!   sp.start();
//!
//!   // In your view function:
//!   try sp.view(writer);

const std = @import("std");
const zcholor = @import("zcholor");

// ── Spinner definitions ───────────────────────────────────────────────────────

/// A spinner definition: a list of frames and the nanoseconds per frame.
pub const SpinnerDef = struct {
    frames: []const []const u8,
    fps_ns: u64, // nanoseconds per frame
};

pub const line = SpinnerDef{
    .frames = &.{ "|", "/", "-", "\\" },
    .fps_ns = std.time.ns_per_s / 10,
};

pub const dot = SpinnerDef{
    .frames = &.{ "⣾ ", "⣽ ", "⣻ ", "⢿ ", "⡿ ", "⣟ ", "⣯ ", "⣷ " },
    .fps_ns = std.time.ns_per_s / 10,
};

pub const mini_dot = SpinnerDef{
    .frames = &.{ "⠋", "⠙", "⠹", "⠸", "⼼", "⠴", "⠦", "⠧", "⠇", "⠏" },
    .fps_ns = std.time.ns_per_s / 12,
};

pub const jump = SpinnerDef{
    .frames = &.{ "⢄", "⢂", "⢁", "⡁", "⡈", "⡐", "⡠" },
    .fps_ns = std.time.ns_per_s / 10,
};

pub const pulse = SpinnerDef{
    .frames = &.{ "█", "▓", "▒", "░" },
    .fps_ns = std.time.ns_per_s / 8,
};

pub const points = SpinnerDef{
    .frames = &.{ "∙∙∙", "●∙∙", "∙●∙", "∙∙●" },
    .fps_ns = std.time.ns_per_s / 7,
};

pub const meter = SpinnerDef{
    .frames = &.{ "▱▱▱", "▰▱▱", "▰▰▱", "▰▰▰", "▰▰▱", "▰▱▱", "▱▱▱" },
    .fps_ns = std.time.ns_per_s / 7,
};

pub const hamburger = SpinnerDef{
    .frames = &.{ "☱", "☲", "☴", "☲" },
    .fps_ns = std.time.ns_per_s / 3,
};

pub const ellipsis = SpinnerDef{
    .frames = &.{ "", ".", "..", "..." },
    .fps_ns = std.time.ns_per_s / 3,
};

// ── Model ─────────────────────────────────────────────────────────────────────

pub const Model = struct {
    spinner: SpinnerDef,
    style: zcholor.Style,
    start_time: ?std.time.Instant,

    pub fn init(spinner_def: SpinnerDef) Model {
        return .{
            .spinner = spinner_def,
            .style = .{},
            .start_time = null,
        };
    }

    /// Start (or restart) the animation from the first frame.
    pub fn start(self: *Model) void {
        self.start_time = std.time.Instant.now() catch null;
    }

    /// Stop the animation; view() will show frame 0 until start() is called again.
    pub fn stop(self: *Model) void {
        self.start_time = null;
    }

    fn currentFrame(self: *const Model) usize {
        const st = self.start_time orelse return 0;
        const now = std.time.Instant.now() catch return 0;
        const elapsed_ns = now.since(st);
        const frame_index = elapsed_ns / self.spinner.fps_ns;
        return @intCast(frame_index % self.spinner.frames.len);
    }

    /// Render the current spinner frame.  Caller owns the returned slice.
    pub fn render(self: *const Model, allocator: std.mem.Allocator) ![]u8 {
        const frame = self.currentFrame();
        return self.style.render(allocator, self.spinner.frames[frame]);
    }

    /// Write the current spinner frame to `writer`.
    pub fn view(self: *const Model, allocator: std.mem.Allocator, writer: std.io.AnyWriter) !void {
        const s = try self.render(allocator);
        defer allocator.free(s);
        try writer.writeAll(s);
    }
};

// ── Tests ─────────────────────────────────────────────────────────────────────

test "spinner renders frame 0 before start" {
    const allocator = std.testing.allocator;
    const m = Model.init(line);
    const s = try m.render(allocator);
    defer allocator.free(s);
    try std.testing.expectEqualStrings("|", s);
}

test "spinner frame count" {
    try std.testing.expectEqual(@as(usize, 4), line.frames.len);
    try std.testing.expectEqual(@as(usize, 8), dot.frames.len);
}
