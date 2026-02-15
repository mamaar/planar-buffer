pub const std = @import("std");

const mem = std.mem;
const Allocator = mem.Allocator;

/// a spatial region used to define a region of interest within a buffer.
pub const Roi = struct {
    x: usize,
    y: usize,
    width: usize,
    height: usize,
};

pub const PlanarBufferOptions = struct {
    width: usize = 0,
    height: usize = 0,
    alignment: usize = 1,
};

/// Represents a multi-channel buffer of homogenous data.
pub fn PlanarBuffer(comptime T: type, comptime numChannels: usize, comptime options: PlanarBufferOptions) type {
    comptime {
        std.debug.assert(std.math.isPowerOfTwo(options.alignment));
    }

    const channelAlignedByteLen = mem.alignForward(usize, options.height * options.width * @sizeOf(T), options.alignment);
    const channelAlignedElemLen = @divExact(channelAlignedByteLen, @sizeOf(T));
    const totalBufferLen = channelAlignedElemLen * numChannels;

    return struct {
        width: usize,
        height: usize,
        data: []T,

        const PlanarBufferT = PlanarBuffer(T, numChannels, options);

        /// Returns the offset of the given channel
        pub fn channelOffset(channel: usize) usize {
            return channel * channelAlignedElemLen;
        }

        /// Returns a bounded slice of the given channel, without potential padding.
        pub fn channelData(self: PlanarBufferT, comptime channel: usize) []T {
            comptime {
                std.debug.assert(channel < numChannels);
            }

            const offset = channelOffset(channel);
            return self.data[offset..][0..channelAlignedElemLen];
        }

        /// Initiates a planar buffer with the given options of width, height and alignment.
        /// The data is zeroed to give predicted values.
        pub fn init(allocator: Allocator) !PlanarBufferT {
            const data = try allocator.alloc(T, totalBufferLen);
            @memset(data, 0);

            return PlanarBufferT{
                .width = options.width,
                .height = options.height,
                .data = data,
            };
        }

        pub fn deinit(self: PlanarBufferT, allocator: Allocator) void {
            allocator.free(self.data);
        }

        pub fn readRegion(self: PlanarBufferT, allocator: Allocator, comptime roi: Roi) !PlanarBuffer(T, numChannels, .{
            .width = roi.width,
            .height = roi.height,
            .alignment = options.alignment,
        }) {
            const RoiPlanarBuffer = PlanarBuffer(T, numChannels, .{
                .width = roi.width,
                .height = roi.height,
                .alignment = options.alignment,
            });

            var region = try RoiPlanarBuffer.init(allocator);
            errdefer region.deinit(allocator);

            for (0..numChannels) |c| {
                for (0..roi.height) |row| {
                    const srcPos = channelOffset(c) + (options.width * (roi.y + row)) + roi.x;
                    const dstPos = RoiPlanarBuffer.channelOffset(c) + (roi.width * row);
                    @memcpy(region.data[dstPos .. dstPos + roi.width], self.data[srcPos .. srcPos + roi.width]);
                }
            }

            return region;
        }
    };
}

test "channel offset" {
    const pb = PlanarBuffer(f32, 1, .{
        .width = 3,
        .height = 3,
        .alignment = 1,
    });

    try std.testing.expectEqual(0, pb.channelOffset(0));
    try std.testing.expectEqual(9, pb.channelOffset(1));

    const pb2 = PlanarBuffer(f32, 1, .{
        .width = 3,
        .height = 3,
        .alignment = 16,
    });

    try std.testing.expectEqual(0, pb2.channelOffset(0));
    try std.testing.expectEqual(12, pb2.channelOffset(1));
}

test "channel data" {
    const allocator = std.testing.allocator;

    const pb = try PlanarBuffer(f32, 1, .{}).init(allocator);
    defer pb.deinit(allocator);

    try std.testing.expectEqual(0, pb.channelData(0).len);

    const pb2 = try PlanarBuffer(f32, 2, .{
        .width = 2,
        .height = 2,
    }).init(std.testing.allocator);
    defer pb2.deinit(allocator);

    try std.testing.expectEqual(4, pb2.channelData(0).len);
    try std.testing.expectEqual(4, pb2.channelData(1).len);
}

test "read region" {
    const allocator = std.testing.allocator;

    var pb = try PlanarBuffer(u8, 2, .{
        .width = 4,
        .height = 4,
        .alignment = 8,
    }).init(allocator);
    defer pb.deinit(allocator);

    for (0..pb.data.len) |i| {
        pb.data[i] = @truncate(i);
    }

    const roi = Roi{
        .x = 1,
        .y = 1,
        .width = 2,
        .height = 2,
    };

    const region = try pb.readRegion(allocator, roi);
    defer region.deinit(allocator);

    try std.testing.expectEqual(roi.width, region.width);
    try std.testing.expectEqual(roi.height, region.height);

    try std.testing.expectEqualSlices(u8, &.{ 5, 6, 9, 10, 0, 0, 0, 0, 21, 22, 25, 26, 0, 0, 0, 0 }, region.data);
}
