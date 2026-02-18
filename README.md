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
