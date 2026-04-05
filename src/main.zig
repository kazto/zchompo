const std = @import("std");
const zchompo = @import("zchompo");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Collect output in a buffer, then flush to stdout
    var out_buf: [65536]u8 = undefined;
    var fbs = std.io.fixedBufferStream(&out_buf);
    const writer = fbs.writer().any();

    // Spinner demo
    var sp = zchompo.spinner.Model.init(zchompo.spinner.dot);
    sp.start();
    try sp.view(allocator, writer);
    try writer.writeByte('\n');

    // Progress demo
    var bar = zchompo.progress.Model.init();
    bar.setPercent(0.65);
    try bar.view(allocator, writer);
    try writer.writeByte('\n');

    // TextInput demo
    var input = try zchompo.textinput.Model.init(allocator);
    defer input.deinit();
    input.setPrompt("Search: ");
    input.setPlaceholder("type here...");
    input.focus();
    try input.view(allocator, writer);
    try writer.writeByte('\n');

    // Write all to stdout
    var stdout_buf: [4096]u8 = undefined;
    var sw = std.fs.File.stdout().writer(&stdout_buf);
    try sw.interface.writeAll(fbs.getWritten());
    try sw.interface.flush();
}
