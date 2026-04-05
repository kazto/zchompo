//! Progress bar component.
//!
//! Example:
//!
//!   var bar = progress.Model.init();
//!   bar.setPercent(0.42);
//!   try bar.view(allocator, writer);

const std = @import("std");
const zcholor = @import("zcholor");

// ── Model ─────────────────────────────────────────────────────────────────────

pub const Model = struct {
    /// Display width of the bar in terminal columns.
    width: usize,

    /// Current progress, clamped to [0.0, 1.0].
    percent: f64,

    /// Character used for the filled portion.
    full_char: []const u8,

    /// Character used for the empty portion.
    empty_char: []const u8,

    /// Whether to show the percentage label on the right.
    show_percentage: bool,

    full_style: zcholor.Style,
    empty_style: zcholor.Style,
    percent_style: zcholor.Style,

    pub fn init() Model {
        return .{
            .width = 40,
            .percent = 0.0,
            .full_char = "█",
            .empty_char = "░",
            .show_percentage = true,
            .full_style = .{ .fg = .{ .ansi = .cyan } },
            .empty_style = .{ .fg = .{ .ansi = .bright_black } },
            .percent_style = .{},
        };
    }

    pub fn setPercent(self: *Model, p: f64) void {
        self.percent = std.math.clamp(p, 0.0, 1.0);
    }

    pub fn setWidth(self: *Model, w: usize) void {
        self.width = w;
    }

    /// Render the progress bar.  Caller owns the returned slice.
    pub fn render(self: *const Model, allocator: std.mem.Allocator) ![]u8 {
        var buf: std.ArrayListUnmanaged(u8) = .empty;
        errdefer buf.deinit(allocator);

        const bar_width = if (self.show_percentage) blk: {
            // Reserve space for " 100%" (5 chars)
            break :blk if (self.width > 5) self.width - 5 else self.width;
        } else self.width;

        const filled: usize = @intFromFloat(@as(f64, @floatFromInt(bar_width)) * self.percent);
        const empty = bar_width - filled;

        // Filled portion
        {
            var segment: std.ArrayListUnmanaged(u8) = .empty;
            defer segment.deinit(allocator);
            for (0..filled) |_| try segment.appendSlice(allocator, self.full_char);
            const styled = try self.full_style.render(allocator, segment.items);
            defer allocator.free(styled);
            try buf.appendSlice(allocator, styled);
        }

        // Empty portion
        {
            var segment: std.ArrayListUnmanaged(u8) = .empty;
            defer segment.deinit(allocator);
            for (0..empty) |_| try segment.appendSlice(allocator, self.empty_char);
            const styled = try self.empty_style.render(allocator, segment.items);
            defer allocator.free(styled);
            try buf.appendSlice(allocator, styled);
        }

        // Percentage label
        if (self.show_percentage) {
            const pct: u32 = @intFromFloat(self.percent * 100.0);
            var tmp: [8]u8 = undefined;
            const label = try std.fmt.bufPrint(&tmp, " {:3}%", .{pct});
            const styled = try self.percent_style.render(allocator, label);
            defer allocator.free(styled);
            try buf.appendSlice(allocator, styled);
        }

        return buf.toOwnedSlice(allocator);
    }

    pub fn view(self: *const Model, allocator: std.mem.Allocator, writer: std.io.AnyWriter) !void {
        const s = try self.render(allocator);
        defer allocator.free(s);
        try writer.writeAll(s);
    }
};

// ── Tests ─────────────────────────────────────────────────────────────────────

test "progress 0 percent" {
    const allocator = std.testing.allocator;
    var m = Model.init();
    m.show_percentage = false;
    m.full_style = .{};
    m.empty_style = .{};
    m.setPercent(0.0);
    const s = try m.render(allocator);
    defer allocator.free(s);
    try std.testing.expectEqual(@as(usize, 40), std.unicode.utf8CountCodepoints(s) catch s.len);
}

test "progress clamp over 1" {
    var m = Model.init();
    m.setPercent(1.5);
    try std.testing.expectEqual(@as(f64, 1.0), m.percent);
}

test "progress clamp under 0" {
    var m = Model.init();
    m.setPercent(-0.5);
    try std.testing.expectEqual(@as(f64, 0.0), m.percent);
}
