# Planar Buffer

A Zig library for working with planar (non-interleaved) buffers.

## Overview

Planar buffers store multi-channel data in a contiguous array, one channel after another. This layout is common in image processing, audio, and signal processing where per-channel operations benefit from sequential memory access.

```
Channel 0                Channel 1
[R0, R1, R2, R3, ...]   [G0, G1, G2, G3, ...]
```

Within each channel, elements are stored in row-major order. When an alignment is specified, each channel is padded to the alignment boundary:

```
Channel 0          pad   Channel 1          pad
[R0, R1, R2, R3,  0, 0] [G0, G1, G2, G3,  0, 0]
```

## Usage

### Creating a buffer

`PlanarBuffer` is parameterized by element type and alignment. The `init` function takes the number of channels, width, and height.

```zig
const std = @import("std");
const mem = std.mem;
const pb = @import("planar-buffer");

// 4-channel 640x480 buffer of f32, 16-byte aligned
const buffer = try pb.PlanarBuffer(f32, mem.Alignment.@"16").init(allocator, 4, 640, 480);
defer buffer.deinit(allocator);
```

### Accessing channel data

`channelData` returns an aligned slice for a given channel. `channelOffset` returns the element offset of a channel within the backing array.

```zig
const ch0 = try buffer.channelData(0);
// ch0 is []align(16) f32 — safe for SIMD loads

const offset = try buffer.channelOffset(1);
// offset into buffer.data where channel 1 begins
```

### Extracting a region

`readRegion` copies a rectangular sub-region into a new buffer.

```zig
const roi = pb.Roi{
    .x = 160,
    .y = 120,
    .width = 160,
    .height = 120,
};

const sub = try buffer.readRegion(allocator, roi);
defer sub.deinit(allocator);
```

### Writing to a channel region

`writeChannel` writes a flat data slice into a rectangular region of a single channel.

```zig
const pixels: []const f32 = &.{ 1.0, 2.0, 3.0, 4.0 };
const region = pb.Roi{ .x = 0, .y = 0, .width = 2, .height = 2 };

try buffer.writeChannel(0, region, pixels);
```

### Copying between buffers

`copyIntoRegion` copies a region from a source buffer into a region of the destination buffer. Both regions must have the same dimensions and both buffers must have the same number of channels.

```zig
var dst = try pb.PlanarBuffer(f32, mem.Alignment.@"16").init(allocator, 4, 640, 480);
defer dst.deinit(allocator);

const srcRoi = pb.Roi{ .x = 0, .y = 0, .width = 100, .height = 100 };
const dstRoi = pb.Roi{ .x = 50, .y = 50, .width = 100, .height = 100 };

try dst.copyIntoRegion(dstRoi, buffer, srcRoi);
```

## SIMD alignment

The `alignment` compile-time parameter pads each channel to the specified byte boundary. The returned slices from `channelData` carry the alignment in the type system, so SIMD loads are safe without a scalar prologue.

| Alignment | Use case |
|-----------|----------|
| `mem.Alignment.@"16"` | 128-bit registers (SSE, NEON) |
| `mem.Alignment.@"32"` | 256-bit registers (AVX2) |

No SIMD intrinsics are included in this library. The aligned slices are meant to be passed to your own vectorized loops or Zig's auto-vectorizer.
