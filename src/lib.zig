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

pub const ChannelInfo = struct {
    name: []const u8,
};

/// Represents a multi-channel buffer of homogenous data.
pub fn PlanarBuffer(comptime T: type, alignment: mem.Alignment) type {
    const DataT = []align(alignment.toByteUnits()) T;

    return struct {
        width: usize,
        height: usize,
        channels: []const ChannelInfo,
        channelAlignedElemLen: usize,
        data: DataT,

        const PlanarBufferT = PlanarBuffer(T, alignment);

        inline fn roiIsOutOfBounds(self: PlanarBufferT, roi: Roi) bool {
            return roi.x + roi.width > self.width or roi.y + roi.height > self.height;
        }

        inline fn channelIndexIsValid(self: PlanarBufferT, chIndex: usize) bool {
            return chIndex < self.channels.len;
        }

        /// Initiates a planar buffer with the given options of width, height and alignment.
        /// The data is zeroed to give predicted values.
        pub fn init(allocator: Allocator, channels: []const ChannelInfo, width: usize, height: usize) !PlanarBufferT {
            const channelLogicalLen = try std.math.mul(usize, width, height);
            const channelAlignedByteLen = mem.alignForward(usize, height * width * @sizeOf(T), alignment.toByteUnits());
            const channelAlignedElemLen = @divExact(channelAlignedByteLen, @sizeOf(T));
            const totalBufferLen = try std.math.mul(usize, channelAlignedElemLen, channels.len);

            const channelSlice = try allocator.alloc(ChannelInfo, channels.len);
            errdefer allocator.free(channelSlice);
            @memcpy(channelSlice, channels);

            const data = try allocator.alignedAlloc(T, alignment, totalBufferLen);
            for (0..channels.len) |channel| {
                const offset = channel * channelAlignedElemLen;
                @memset(data[offset .. offset + channelAlignedElemLen][channelLogicalLen..], 0);
            }

            return PlanarBufferT{
                .width = width,
                .height = height,
                .channels = channelSlice,
                .channelAlignedElemLen = channelAlignedElemLen,
                .data = data,
            };
        }

        pub fn deinit(self: PlanarBufferT, allocator: Allocator) void {
            allocator.free(self.channels);
            allocator.free(self.data);
        }

        /// Get the channel index by name
        pub fn channelIndex(self: PlanarBufferT, name: []const u8) !usize {
            for (self.channels, 0..) |channel, i| {
                if (std.mem.eql(u8, channel.name, name)) {
                    return i;
                }
            }
            return error.ChannelNotFound;
        }

        /// Returns the offset of the given channel
        pub fn channelOffset(self: PlanarBufferT, chIndex: usize) !usize {
            if (!self.channelIndexIsValid(chIndex)) {
                return error.InvalidChannelIndex;
            }
            return std.math.mul(usize, chIndex, self.channelAlignedElemLen);
        }

        /// Returns a bounded slice of the given channel, without potential padding.
        pub fn channelData(self: PlanarBufferT, comptime channel: usize) !DataT {
            const offset = try self.channelOffset(channel);
            return self.data[offset..][0..self.channelAlignedElemLen];
        }

        /// Reads a region from the buffer into a new buffer of the same format.
        pub fn readRegion(self: PlanarBufferT, allocator: Allocator, roi: Roi) !PlanarBufferT {
            if (self.roiIsOutOfBounds(roi)) {
                return error.OutOfBounds;
            }

            var region = try PlanarBufferT.init(allocator, self.channels, roi.width, roi.height);
            errdefer region.deinit(allocator);

            for (0..self.channels.len) |c| {
                const selfOffset = try self.channelOffset(c);
                const regionOffset = try region.channelOffset(c);
                for (0..roi.height) |row| {
                    const srcPos = selfOffset + (self.width * (roi.y + row)) + roi.x;
                    const dstPos = regionOffset + (roi.width * row);
                    @memcpy(region.data[dstPos .. dstPos + roi.width], self.data[srcPos .. srcPos + roi.width]);
                }
            }

            return region;
        }

        /// Copies a region from one buffer to another.
        pub fn copyIntoRegion(self: PlanarBufferT, region: Roi, sourceBuffer: PlanarBufferT, sourceRegion: Roi) !void {
            if (region.width != sourceRegion.width or region.height != sourceRegion.height) {
                return error.InvalidRegionSize;
            }

            if (self.roiIsOutOfBounds(region) or sourceBuffer.roiIsOutOfBounds(sourceRegion)) {
                return error.OutOfBounds;
            }

            if (self.channels.len != sourceBuffer.channels.len) {
                return error.IncompatibleChannelCount;
            }

            for (0..self.channels.len) |channel| {
                const selfPos = try self.channelOffset(channel);
                const sourcePos = try sourceBuffer.channelOffset(channel);
                for (0..region.height) |row| {
                    const selfRegionOffset = selfPos + (self.width * (region.y + row)) + region.x;
                    const sourceRegionOffset = sourcePos + (sourceBuffer.width * (sourceRegion.y + row)) + sourceRegion.x;
                    @memcpy(self.data[selfRegionOffset .. selfRegionOffset + region.width], sourceBuffer.data[sourceRegionOffset .. sourceRegionOffset + sourceRegion.width]);
                }
            }
        }

        /// Writes data to a region of a single channel in the buffer.
        pub fn writeChannel(self: PlanarBufferT, chIndex: usize, region: Roi, data: []const T) !void {
            if (!self.channelIndexIsValid(chIndex)) {
                return error.InvalidChannelIndex;
            }

            if (data.len != region.width * region.height) {
                return error.InvalidDataSize;
            }

            if (self.roiIsOutOfBounds(region)) {
                return error.OutOfBounds;
            }

            const chOffset = try self.channelOffset(chIndex);
            for (0..region.height) |row| {
                const rowOffset = chOffset + (self.width * (region.y + row)) + region.x;
                @memcpy(self.data[rowOffset .. rowOffset + region.width], data[row * region.width .. row * region.width + region.width]);
            }
        }
    };
}

test "channel offset" {
    const allocator = std.testing.allocator;

    const pb = try PlanarBuffer(f32, mem.Alignment.@"1").init(allocator, &.{.{ .name = "channel1" }}, 3, 3);
    defer pb.deinit(allocator);

    try std.testing.expectEqual(0, pb.channelOffset(0));
    try std.testing.expectError(error.InvalidChannelIndex, pb.channelOffset(1));

    const pb2 = try PlanarBuffer(f32, mem.Alignment.@"16").init(allocator, &.{ .{ .name = "channel1" }, .{ .name = "channel2" } }, 3, 3);
    defer pb2.deinit(allocator);

    try std.testing.expectEqual(0, pb2.channelOffset(0));
    try std.testing.expectEqual(12, pb2.channelOffset(1));
}

test "channel data" {
    const allocator = std.testing.allocator;

    const pb = try PlanarBuffer(f32, mem.Alignment.@"1").init(allocator, &.{.{ .name = "channel1" }}, 0, 0);
    defer pb.deinit(allocator);

    const chData = try pb.channelData(0);
    try std.testing.expectEqual(0, chData.len);

    const pb2 = try PlanarBuffer(f32, mem.Alignment.@"1").init(
        allocator,
        &.{ .{ .name = "channel1" }, .{ .name = "channel2" } },
        2,
        2,
    );
    defer pb2.deinit(allocator);

    const chData0 = try pb2.channelData(0);
    try std.testing.expectEqual(4, chData0.len);
    try std.testing.expectError(error.InvalidChannelIndex, pb2.channelData(3));
}

test "read region" {
    const allocator = std.testing.allocator;

    var pb = try PlanarBuffer(u8, mem.Alignment.@"8").init(
        allocator,
        &.{ .{ .name = "channel1" }, .{ .name = "channel2" } },
        4,
        4,
    );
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
