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

## Usage

### Create a planar buffer

```zig
const pb = try PlanarBuffer(f32, 4, .{
    .width = 640,
    .height = 480,
    .alignment = 16,
}).init(allocator);
defer pb.deinit();

// Extract a subbuffer
const roi = Roi{
    .x = 160,
    .y = 120,
    .width = 160,
    .height = 120,
};
const subRegion = try pb.readRegion(allocator, roi);
defer subRegion.deinit();

```
