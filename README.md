# Planar Buffer

A Zig library for working with planar buffers.


## Overview

Planar buffers are a data structure that stores data in contiguous array of data. This means that all data is stored in a single array, one channel after another. This allows for efficient memory access and manipulation of data.

---

### 2D Buffers

For 2D buffers, the data is stored one row after another. Row-major storage.

    [R1, R1, R1, R1, R2, R2, R2, R2, R3, R3, R3, R3]
    
If the planar buffer is configured with an alignment, the channel is padded with zeros at the end.

    [R1, R1, R1, R1, R2, R2, R2, R2, R3, R3, R3, R3, 0, 0, 0, 0]

### 1D Buffers

A 1D buffer is a buffer of a single row.


---

## SIMD

The `alignment` parameter is the main lever for SIMD-friendly use. When you pass an alignment value, each channel's allocation is padded to that boundary, and the backing slice is tagged with the same alignment in the type system.

This means that when you call `channelData()`, the returned slice is guaranteed to start on an aligned address — no scalar prologue needed for a SIMD load. For `f32` data and 128-bit registers (SSE / NEON), use `mem.Alignment.@"16"`. For 256-bit (AVX2), use `mem.Alignment.@"32"`.

```zig
// 32-byte aligned channels — each channelData() slice is safe to load with AVX2
const buffer = try pb.PlanarBuffer(f32, mem.Alignment.@"32").init(allocator, 4, 640, 480);
```

No explicit SIMD intrinsics live in this library. The aligned slices are meant to be handed directly to your own vectorized loops or to Zig's auto-vectorizer; the library just ensures the data contract that makes that safe.

---

## Usage

### Create a planar buffer

```zig
const std = @import("std");
const mem = std.mem;
const pb = @import("planar-buffer");

const buffer = try pb.PlanarBuffer(f32, mem.Alignment.@"16").init(allocator, 4, 640, 480);
defer buffer.deinit(allocator);

// Extract a subbuffer
const roi = pb.Roi{
    .x = 160,
    .y = 120,
    .width = 160,
    .height = 120,
};
const subRegion = try buffer.readRegion(allocator, roi);
defer subRegion.deinit(allocator);
```
