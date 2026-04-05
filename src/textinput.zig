//! TextInput component — a single-line text input field.
//!
//! Integrates with zchomptic for key event handling.
//!
//! Example:
//!
//!   var input = try textinput.Model.init(allocator);
//!   defer input.deinit();
//!   input.setPrompt("> ");
//!   _ = input.focus();
//!
//!   // In update():
//!   input.update(msg);
//!
//!   // In view():
//!   try input.view(allocator, writer);

const std = @import("std");
const zcholor = @import("zcholor");
const zchomptic = @import("zchomptic");
const cursor_mod = @import("cursor.zig");

const KeyMsg = zchomptic.key.KeyMsg;
const Key = zchomptic.key.Key;
const KeyCode = zchomptic.key.KeyCode;
const Msg = zchomptic.msg.Msg;

// ── Echo mode ─────────────────────────────────────────────────────────────────

pub const EchoMode = enum {
    /// Show text as-is (default).
    normal,
    /// Show EchoChar instead of actual characters.
    password,
    /// Show nothing.
    none,
};

// ── Styles ────────────────────────────────────────────────────────────────────

pub const Styles = struct {
    prompt: zcholor.Style = .{},
    text: zcholor.Style = .{},
    placeholder: zcholor.Style = .{ .fg = .{ .ansi = .bright_black } },
    cursor: zcholor.Style = .{ .reverse = true },
};

// ── Model ─────────────────────────────────────────────────────────────────────

pub const Model = struct {
    allocator: std.mem.Allocator,

    /// The text buffer (Unicode codepoints).
    value: std.ArrayListUnmanaged(u21),

    /// Cursor position (index into value).
    pos: usize,

    prompt: []const u8,
    placeholder: []const u8,
    echo_mode: EchoMode,
    echo_char: u21,

    /// Maximum number of characters (0 = unlimited).
    char_limit: usize,

    focused: bool,

    styles: Styles,

    cursor: cursor_mod.Model,

    pub fn init(allocator: std.mem.Allocator) !Model {
        return .{
            .allocator = allocator,
            .value = .empty,
            .pos = 0,
            .prompt = "> ",
            .placeholder = "",
            .echo_mode = .normal,
            .echo_char = '*',
            .char_limit = 0,
            .focused = false,
            .styles = .{},
            .cursor = cursor_mod.Model.init(),
        };
    }

    pub fn deinit(self: *Model) void {
        self.value.deinit(self.allocator);
    }

    // ── Configuration ─────────────────────────────────────────────────────────

    pub fn setPrompt(self: *Model, p: []const u8) void {
        self.prompt = p;
    }

    pub fn setPlaceholder(self: *Model, p: []const u8) void {
        self.placeholder = p;
    }

    pub fn setEchoMode(self: *Model, mode: EchoMode) void {
        self.echo_mode = mode;
    }

    pub fn setCharLimit(self: *Model, limit: usize) void {
        self.char_limit = limit;
    }

    pub fn setStyles(self: *Model, s: Styles) void {
        self.styles = s;
        self.cursor.style = s.cursor;
    }

    // ── Focus ─────────────────────────────────────────────────────────────────

    pub fn focus(self: *Model) void {
        self.focused = true;
        self.cursor.setMode(.blink);
    }

    pub fn blur(self: *Model) void {
        self.focused = false;
        self.cursor.setMode(.hide);
    }

    pub fn isFocused(self: *const Model) bool {
        return self.focused;
    }

    // ── Value access ──────────────────────────────────────────────────────────

    /// Get the current input value as a UTF-8 string.  Caller owns the result.
    pub fn getValue(self: *const Model, allocator: std.mem.Allocator) ![]u8 {
        var buf: std.ArrayListUnmanaged(u8) = .empty;
        errdefer buf.deinit(allocator);
        var tmp: [4]u8 = undefined;
        for (self.value.items) |cp| {
            const len = std.unicode.utf8Encode(cp, &tmp) catch continue;
            try buf.appendSlice(allocator, tmp[0..len]);
        }
        return buf.toOwnedSlice(allocator);
    }

    /// Set the input value from a UTF-8 string.
    pub fn setValue(self: *Model, s: []const u8) !void {
        self.value.clearRetainingCapacity();
        var it = std.unicode.Utf8View.init(s) catch return;
        var iter = it.iterator();
        while (iter.nextCodepoint()) |cp| {
            if (self.char_limit > 0 and self.value.items.len >= self.char_limit) break;
            try self.value.append(self.allocator, @intCast(cp));
        }
        self.pos = self.value.items.len;
    }

    /// Clear the input.
    pub fn reset(self: *Model) void {
        self.value.clearRetainingCapacity();
        self.pos = 0;
    }

    // ── Update ────────────────────────────────────────────────────────────────

    pub fn update(self: *Model, msg: Msg) void {
        if (!self.focused) return;
        switch (msg) {
            .key_press => |k| self.handleKey(k),
            else => {},
        }
    }

    fn handleKey(self: *Model, k: KeyMsg) void {
        switch (k.key) {
            .char => |cp| {
                if (self.char_limit > 0 and self.value.items.len >= self.char_limit) return;
                self.insertCodepoint(cp) catch return;
            },
            .code => |code| switch (code) {
                .left => self.moveCursorLeft(),
                .right => self.moveCursorRight(),
                .home => self.pos = 0,
                .end => self.pos = self.value.items.len,
                .backspace => self.deleteBackward(),
                .delete => self.deleteForward(),
                else => {},
            },
            .ctrl => |c| switch (c) {
                // ctrl+a = home
                1 => self.pos = 0,
                // ctrl+e = end
                5 => self.pos = self.value.items.len,
                // ctrl+b = left
                2 => self.moveCursorLeft(),
                // ctrl+f = right
                6 => self.moveCursorRight(),
                // ctrl+h = backspace
                8 => self.deleteBackward(),
                // ctrl+d = delete forward
                4 => self.deleteForward(),
                // ctrl+k = delete to end
                11 => {
                    if (self.pos < self.value.items.len)
                        self.value.shrinkRetainingCapacity(self.pos);
                },
                // ctrl+u = delete to start
                21 => {
                    if (self.pos > 0) {
                        const tail = self.value.items[self.pos..];
                        std.mem.copyForwards(u21, self.value.items, tail);
                        self.value.shrinkRetainingCapacity(tail.len);
                        self.pos = 0;
                    }
                },
                // ctrl+w = delete word backward
                23 => self.deleteWordBackward(),
                else => {},
            },
        }
    }

    fn insertCodepoint(self: *Model, cp: u21) !void {
        try self.value.insert(self.allocator, self.pos, cp);
        self.pos += 1;
    }

    fn moveCursorLeft(self: *Model) void {
        if (self.pos > 0) self.pos -= 1;
    }

    fn moveCursorRight(self: *Model) void {
        if (self.pos < self.value.items.len) self.pos += 1;
    }

    fn deleteBackward(self: *Model) void {
        if (self.pos == 0 or self.value.items.len == 0) return;
        _ = self.value.orderedRemove(self.pos - 1);
        self.pos -= 1;
    }

    fn deleteForward(self: *Model) void {
        if (self.pos >= self.value.items.len) return;
        _ = self.value.orderedRemove(self.pos);
    }

    fn deleteWordBackward(self: *Model) void {
        if (self.pos == 0) return;
        // Skip trailing spaces
        var i = self.pos;
        while (i > 0 and self.value.items[i - 1] == ' ') i -= 1;
        // Skip word characters
        while (i > 0 and self.value.items[i - 1] != ' ') i -= 1;
        const count = self.pos - i;
        var j: usize = 0;
        while (j < count) : (j += 1) {
            _ = self.value.orderedRemove(i);
        }
        self.pos = i;
    }

    // ── View ──────────────────────────────────────────────────────────────────

    fn echoCodepoint(self: *const Model, cp: u21, buf: *[4]u8) []const u8 {
        return switch (self.echo_mode) {
            .normal => blk: {
                const len = std.unicode.utf8Encode(cp, buf) catch 1;
                break :blk buf[0..len];
            },
            .password => blk: {
                const len = std.unicode.utf8Encode(self.echo_char, buf) catch 1;
                break :blk buf[0..len];
            },
            .none => "",
        };
    }

    pub fn view(self: *Model, allocator: std.mem.Allocator, writer: std.io.AnyWriter) !void {
        // Prompt
        const prompt_s = try self.styles.prompt.render(allocator, self.prompt);
        defer allocator.free(prompt_s);
        try writer.writeAll(prompt_s);

        if (self.value.items.len == 0) {
            // Placeholder
            if (self.placeholder.len > 0) {
                // First char under cursor, rest as placeholder text
                var it = std.unicode.Utf8View.init(self.placeholder) catch {
                    try writer.writeAll(self.placeholder);
                    return;
                };
                var iter = it.iterator();
                var first = true;
                while (iter.nextCodepoint()) |cp| {
                    var tmp: [4]u8 = undefined;
                    const len = std.unicode.utf8Encode(@intCast(cp), &tmp) catch continue;
                    const ch = tmp[0..len];
                    if (first) {
                        self.cursor.setChar(ch);
                        try self.cursor.view(allocator, writer);
                        first = false;
                    } else {
                        const styled = try self.styles.placeholder.render(allocator, ch);
                        defer allocator.free(styled);
                        try writer.writeAll(styled);
                    }
                }
            } else {
                // Empty cursor
                self.cursor.setChar(" ");
                try self.cursor.view(allocator, writer);
            }
            return;
        }

        // Text before cursor
        {
            var buf: std.ArrayListUnmanaged(u8) = .empty;
            defer buf.deinit(allocator);
            var tmp: [4]u8 = undefined;
            for (self.value.items[0..self.pos]) |cp| {
                const ch = self.echoCodepoint(cp, &tmp);
                try buf.appendSlice(allocator, ch);
            }
            const styled = try self.styles.text.render(allocator, buf.items);
            defer allocator.free(styled);
            try writer.writeAll(styled);
        }

        // Cursor character
        if (self.pos < self.value.items.len) {
            var tmp: [4]u8 = undefined;
            const ch = self.echoCodepoint(self.value.items[self.pos], &tmp);
            self.cursor.setChar(ch);
        } else {
            self.cursor.setChar(" ");
        }
        try self.cursor.view(allocator, writer);

        // Text after cursor
        if (self.pos < self.value.items.len) {
            var buf: std.ArrayListUnmanaged(u8) = .empty;
            defer buf.deinit(allocator);
            var tmp: [4]u8 = undefined;
            for (self.value.items[self.pos + 1 ..]) |cp| {
                const ch = self.echoCodepoint(cp, &tmp);
                try buf.appendSlice(allocator, ch);
            }
            const styled = try self.styles.text.render(allocator, buf.items);
            defer allocator.free(styled);
            try writer.writeAll(styled);
        }
    }
};

// ── Tests ─────────────────────────────────────────────────────────────────────

test "textinput basic insert and value" {
    const allocator = std.testing.allocator;
    var m = try Model.init(allocator);
    defer m.deinit();

    try m.setValue("hello");
    const v = try m.getValue(allocator);
    defer allocator.free(v);
    try std.testing.expectEqualStrings("hello", v);
    try std.testing.expectEqual(@as(usize, 5), m.pos);
}

test "textinput reset" {
    const allocator = std.testing.allocator;
    var m = try Model.init(allocator);
    defer m.deinit();

    try m.setValue("abc");
    m.reset();
    try std.testing.expectEqual(@as(usize, 0), m.value.items.len);
    try std.testing.expectEqual(@as(usize, 0), m.pos);
}

test "textinput char limit" {
    const allocator = std.testing.allocator;
    var m = try Model.init(allocator);
    defer m.deinit();
    m.setCharLimit(3);

    try m.setValue("hello");
    try std.testing.expectEqual(@as(usize, 3), m.value.items.len);
}

test "textinput key insert and delete" {
    const allocator = std.testing.allocator;
    var m = try Model.init(allocator);
    defer m.deinit();
    m.focus();

    m.update(.{ .key_press = .{ .key = .{ .char = 'a' } } });
    m.update(.{ .key_press = .{ .key = .{ .char = 'b' } } });
    m.update(.{ .key_press = .{ .key = .{ .char = 'c' } } });

    {
        const v = try m.getValue(allocator);
        defer allocator.free(v);
        try std.testing.expectEqualStrings("abc", v);
    }

    // Backspace
    m.update(.{ .key_press = .{ .key = .{ .code = .backspace } } });
    {
        const v = try m.getValue(allocator);
        defer allocator.free(v);
        try std.testing.expectEqualStrings("ab", v);
    }
}
