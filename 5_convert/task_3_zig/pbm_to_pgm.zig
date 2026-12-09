// Build with Zig 0.17: zig build-exe pbm_to_pgm.zig
const std = @import("std");
const Io = std.Io;

const Tokens = struct {
    reader: *Io.Reader,
    allocator: std.mem.Allocator,
    buffer: std.ArrayList(u8) = .empty,

    fn next(self: *Tokens) !?[]const u8 {
        self.buffer.clearRetainingCapacity();
        while (true) {
            const byte = self.reader.takeByte() catch |err| switch (err) {
                error.EndOfStream => break,
                else => return err,
            };
            if (byte == '#') {
                try self.skipComment();
            } else if (!std.ascii.isWhitespace(byte)) {
                try self.buffer.append(self.allocator, byte);
                continue;
            }
            if (self.buffer.items.len != 0) break;
        }
        return if (self.buffer.items.len == 0) null else self.buffer.items;
    }

    fn skipComment(self: *Tokens) !void {
        while (true) {
            const byte = self.reader.takeByte() catch |err| switch (err) {
                error.EndOfStream => return,
                else => return err,
            };
            if (byte == '\n' or byte == '\r') return;
        }
    }

    fn readDimension(self: *Tokens) !usize {
        const token = (try self.next()) orelse return error.MissingDimension;
        for (token) |byte| {
            if (!std.ascii.isDigit(byte)) return error.InvalidDimension;
        }
        const value = std.fmt.parseInt(usize, token, 10) catch return error.InvalidDimension;
        if (value < 1 or value > 4096) return error.InvalidDimension;
        return value;
    }
};

fn convert(init: std.process.Init, input_path: []const u8, output_path: []const u8) !void {
    const io = init.io;
    const cwd = Io.Dir.cwd();
    const input = try cwd.openFile(io, input_path, .{});
    defer input.close(io);
    var read_buffer: [8192]u8 = undefined;
    var reader = input.reader(io, &read_buffer);
    var tokens: Tokens = .{ .reader = &reader.interface, .allocator = init.gpa };
    defer tokens.buffer.deinit(init.gpa);

    const magic = (try tokens.next()) orelse return error.InvalidHeader;
    if (!std.mem.eql(u8, magic, "P1")) return error.InvalidHeader;
    const width = try tokens.readDimension();
    const height = try tokens.readDimension();

    var output = try cwd.createFileAtomic(io, output_path, .{ .replace = true });
    defer output.deinit(io);
    var write_buffer: [8192]u8 = undefined;
    var writer = output.file.writer(io, &write_buffer);
    try writer.interface.print("P2\n{d} {d}\n255\n", .{ width, height });
    for (0..height) |_| {
        for (0..width) |column| {
            const pixel = (try tokens.next()) orelse return error.TooFewPixels;
            if (pixel.len != 1 or (pixel[0] != '0' and pixel[0] != '1')) {
                return error.InvalidPixel;
            }
            if (column != 0) try writer.interface.writeByte(' ');
            try writer.interface.writeAll(if (pixel[0] == '1') "0" else "255");
        }
        try writer.interface.writeByte('\n');
    }
    if (try tokens.next() != null) return error.TooManyPixels;
    try writer.interface.flush();
    try output.replace(io);
}

pub fn main(init: std.process.Init) !void {
    const arguments = try init.minimal.args.toSlice(init.arena.allocator());
    if (arguments.len != 3) {
        std.debug.print("Usage: pbm_to_pgm INPUT.pbm OUTPUT.pgm\n", .{});
        std.process.exit(1);
    }
    convert(init, arguments[1], arguments[2]) catch |err| {
        std.debug.print("Conversion failed: {s}\n", .{@errorName(err)});
        std.process.exit(1);
    };
}
