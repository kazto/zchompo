//! zchompo — a Zig re-implementation of charmbracelet/bubbles.
//!
//! Provides reusable TUI components that integrate with the zchomptic
//! framework (Elm-architecture terminal UI).
//!
//! Available components:
//!
//!   - spinner    — animated spinner driven by wall-clock time
//!   - cursor     — blinking or static virtual cursor
//!   - textinput  — single-line text input field
//!   - progress   — progress bar

pub const spinner = @import("spinner.zig");
pub const cursor = @import("cursor.zig");
pub const textinput = @import("textinput.zig");
pub const progress = @import("progress.zig");

test {
    _ = @import("spinner.zig");
    _ = @import("cursor.zig");
    _ = @import("textinput.zig");
    _ = @import("progress.zig");
}
