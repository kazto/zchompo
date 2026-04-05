//! Cursor component — a blinking or static virtual cursor for text rendering.
//!
//! Example:
//!
//!   var cur = cursor.Model.init();
//!   cur.setChar("a");
//!   try cur.view(allocator, writer);

const std = @import("std");
const zcholor = @import("zcholor");

// ── Cursor mode ───────────────────────────────────────────────────────────────

pub const CursorMode = enum {
    /// Cursor is visible and static.
    static,
    /// Cursor blinks based on elapsed time.
    blink,
    /// Cursor is hidden.
    hide,
};

// ── Model ─────────────────────────────────────────────────────────────────────

/// Default blink period: cursor on/off every 530ms (like most terminals).
pub const default_blink_ns: u64 = 530 * std.time.ns_per_ms;

pub const Model = struct {
    mode: CursorMode,
    style: zcholor.Style,
    text_style: zcholor.Style,
    char: []const u8,
    blink_ns: u64,
    start_time: ?std.time.Instant,

    pub fn init() Model {
        return .{
            .mode = .blink,
            .style = .{ .reverse = true },
            .text_style = .{},
            .char = " ",
            .blink_ns = default_blink_ns,
            .start_time = std.time.Instant.now() catch null,
        };
    }

    /// Set the character displayed under the cursor.
    pub fn setChar(self: *Model, ch: []const u8) void {
        self.char = ch;
    }

    pub fn setMode(self: *Model, mode: CursorMode) void {
        self.mode = mode;
        if (mode == .blink) {
            self.start_time = std.time.Instant.now() catch null;
        }
    }

    /// Returns true if the cursor should currently be visible.
    fn isVisible(self: *const Model) bool {
        return switch (self.mode) {
            .hide => false,
            .static => true,
            .blink => blk: {
                const st = self.start_time orelse break :blk true;
                const now = std.time.Instant.now() catch break :blk true;
                const elapsed_ns = now.since(st);
                // Alternate on/off each blink_ns period.
                const period: u64 = elapsed_ns / self.blink_ns;
                break :blk (period % 2) == 0;
            },
        };
    }

    /// Render the cursor character.  Returns allocated string; caller owns it.
    pub fn render(self: *const Model, allocator: std.mem.Allocator) ![]u8 {
        if (!self.isVisible()) {
            // When invisible, render the character without cursor styling.
            return self.text_style.render(allocator, self.char);
        }
        return self.style.render(allocator, self.char);
    }

    /// Write the cursor to `writer`.
    pub fn view(self: *const Model, allocator: std.mem.Allocator, writer: std.io.AnyWriter) !void {
        const s = try self.render(allocator);
        defer allocator.free(s);
        try writer.writeAll(s);
    }
};

// ── Tests ─────────────────────────────────────────────────────────────────────

test "cursor hidden renders plain char" {
    const allocator = std.testing.allocator;
    var m = Model.init();
    m.setMode(.hide);
    m.setChar("X");
    const s = try m.render(allocator);
    defer allocator.free(s);
    try std.testing.expectEqualStrings("X", s);
}

test "cursor static renders with reverse style" {
    const allocator = std.testing.allocator;
    var m = Model.init();
    m.setMode(.static);
    m.setChar("A");
    const s = try m.render(allocator);
    defer allocator.free(s);
    // Reverse style wraps with ANSI escape
    try std.testing.expect(s.len > 1);
}
