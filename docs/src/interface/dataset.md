# Dataset

```@meta
CurrentModule = HDF5
```

Many dataset operations are available through the indexing interface, which is aliased to the functional interface. Below describes the functional interface.

## Datasets as arrays

`Dataset{T,N}` is an `AbstractArray{T,N}`. `T` is the type returned by `read` (for example `String` for a string dataset) and `N` is the number of dimensions; both are determined when the dataset is opened. Generic array functions such as `sum`, `collect`, `map` and broadcasting therefore work, but they read the dataset one element at a time.

For chunk-aware reads and reductions, fancy and boolean-mask indexing, and `view`, wrap a dataset with the separate [HDF5DiskArrays.jl](https://github.com/JuliaIO/HDF5.jl/tree/master/HDF5DiskArrays) package, which implements the [DiskArrays.jl](https://github.com/JuliaIO/DiskArrays.jl) interface. HDF5.jl does not depend on DiskArrays.jl.

```@docs
HDF5.read_block!
HDF5.write_block!
HDF5.normalized_jl_type
```

## Functional interface

```@docs
Dataset
create_dataset
Base.copyto!
Base.similar
create_external_dataset
get_datasets
open_dataset
write_dataset
read_dataset
```

## Chunks

```@docs
do_read_chunk
do_write_chunk
get_chunk_index
get_chunk_info_all
get_chunk_length
get_chunk_offset
get_num_chunks
get_num_chunks_per_dim
read_chunk
write_chunk
```

### Private Implementation

These functions select private implementations of the public high-level API.
They should be used for diagnostic purposes only.

```@docs
_get_chunk_info_all_by_index
_get_chunk_info_all_by_iter
```
