# HDF5DiskArrays.jl

[DiskArrays.jl](https://github.com/JuliaIO/DiskArrays.jl) support for [HDF5.jl](https://github.com/JuliaIO/HDF5.jl).

`HDF5.Dataset{T,N}` is an `AbstractArray{T,N}`, but generic array operations read one element at a time. This package provides `HDF5DiskArrays.Dataset{T,N}`, a wrapper that implements the `DiskArrays.AbstractDiskArray` interface on top of HDF5.jl's block read/write primitives (`HDF5.read_block!`, `HDF5.write_block!`) and chunk introspection. You gain chunk-aware reads, fancy and boolean-mask indexing, `view`, and chunk-aware broadcasting and reductions.

HDF5.jl does not depend on DiskArrays.jl, so users who do not need these features are not affected by its method invalidations.

```julia
using HDF5, HDF5DiskArrays

h5open("data.h5", "r") do f
    d = HDF5DiskArrays.Dataset(f["x"])       # wrap an existing dataset
    d = HDF5DiskArrays.open_dataset(f, "x")  # or open one directly
    d[d .> 0]                                # boolean-mask indexing
    sum(d)                                   # chunk-aware reduction
    parent(d)                                # the underlying HDF5.Dataset
end
```
