# Upgrading to v0.18

This page describes the breaking changes in HDF5.jl v0.18 and how to recover the previous
behavior. See also [HISTORY.md](https://github.com/JuliaIO/HDF5.jl/blob/master/HISTORY.md).

## `Dataset` is now an `AbstractArray`

In v0.17 an [`HDF5.Dataset`](@ref) was an opaque handle. In v0.18 it is the parametric type
`Dataset{T,N} <: AbstractArray{T,N}`:

* `T` is the type that `read` returns, e.g. `Int64`, or `String` for a string dataset. It is
  the *normalized* type (`HDF5.normalized_jl_type`), not the memory layout used internally.
* `N` is the number of dimensions of the dataspace. A scalar dataset has `N == 0`.
* Both are determined when the dataset is opened.

This lets a dataset be used wherever an `AbstractArray` is accepted, but it changes the
behavior of the following.

### Equality and hashing now compare contents

In v0.17 `==`, `isequal` and `hash` on datasets were identity-based. Because a `Dataset` is
now an `AbstractArray`, they compare **contents**, which reads the entire dataset from disk:

```julia
h5open("file.h5", "w") do f
    f["a"] = [1, 2, 3]
    f["b"] = [1, 2, 3]
    a, b = f["a"], f["b"]
    a == b   # v0.17: false,  v0.18: true (and both datasets are read)
end
```

A dataset used as a `Dict` key or an element of a `Set` is hashed by its contents, which reads
all of it, and two datasets with equal contents are treated as the same key.

To recover the previous behavior:

```julia
a === b                                  # identity, as `==` used to be
d = IdDict{HDF5.Dataset,Int}()           # identity-keyed dictionary
d[a] = 1

# Or key by location in the file instead of by handle:
key(x) = (HDF5.filename(x), HDF5.name(x))
Dict(key(a) => 1)
```

To compare contents explicitly, which is clearer and reads each dataset once, use
`read(a) == read(b)`.

### Generic array operations read one element at a time

Functions such as `sum`, `map`, `collect`, `iterate`, `copy` and broadcasting now work on a
dataset because it is an `AbstractArray`. They are implemented with scalar indexing, so each
element is a separate HDF5 read. This is correct but very slow for large datasets.

Read the data into memory first, or read it in blocks:

```julia
sum(read(dset))        # read everything once, then reduce in memory
dset[]                 # whole dataset, same as `read(dset)`
dset[1:100, :]         # hyperslab
```

For datasets that do not fit in memory, wrap the dataset with
[HDF5DiskArrays.jl](https://github.com/JuliaIO/HDF5.jl/tree/master/HDF5DiskArrays). Its
`HDF5DiskArrays.Dataset` implements the [DiskArrays.jl](https://github.com/JuliaIO/DiskArrays.jl)
interface, so reads, broadcasts and reductions go through the dataset's chunks. It also supports
boolean-mask and `CartesianIndex` indexing and `view`:

```julia
using HDF5, HDF5DiskArrays

h5open("file.h5") do f
    d = HDF5DiskArrays.open_dataset(f, "x")   # or HDF5DiskArrays.Dataset(f["x"])
    sum(d)                                    # chunk-aware reduction
    d[d .> 0]                                 # boolean-mask indexing
    parent(d)                                 # the underlying HDF5.Dataset
end
```

HDF5.jl itself does not depend on DiskArrays.jl, so loading HDF5.jl alone is not affected by
that package's method invalidations.

### `Dataset` is a parametric type

`HDF5.Dataset` is now a `UnionAll`. Type annotations such as `x::HDF5.Dataset` and
`T <: HDF5.Dataset` still work, but code that matches the exact type no longer does:

```julia
typeof(d) === HDF5.Dataset      # v0.17: true,  v0.18: false (typeof(d) is Dataset{Int64,2})
typeof(d) <: HDF5.Dataset       # true in both

f(::Type{HDF5.Dataset}) = ...   # v0.17: matched; v0.18: write ::Type{<:HDF5.Dataset}
```

The `HDF5.Dataset(id, file)` constructor still works. It now determines `T` and `N` from the
dataset, which costs two extra library calls per open.

### Opening a dataset inspects its datatype and dataspace

Because `T` and `N` are needed to construct the dataset, opening one (`f["name"]`,
`open_dataset`, `create_dataset`) now maps the dataset's datatype to a Julia type. If the
datatype cannot be mapped, the error is raised when the dataset is opened. In v0.17 it was
raised at the first `read`.

If you need to inspect a dataset whose datatype HDF5.jl cannot map, use the low-level API,
which does not construct a `Dataset`:

```julia
id = HDF5.API.h5d_open(f, "name", HDF5.API.H5P_DEFAULT)
try
    dtype = HDF5.Datatype(HDF5.API.h5d_get_type(id), f)
    try
        HDF5.API.h5t_get_class(dtype)
    finally
        close(dtype)
    end
finally
    HDF5.API.h5d_close(id)
end
```

## Groups and files are now `AbstractDict`s

[`HDF5.Group`](@ref) and [`HDF5.File`](@ref) are now `AbstractDict{String,Any}`, which enables
REPL tab-completion of `store["path<TAB>"]`.

* Iterating a group or file yields `name => object` pairs instead of the bare object:

  ```julia
  for x in group ... end            # v0.17: x is the object
  for (name, x) in group ... end    # v0.18: name and object
  for x in values(group) ... end    # v0.18: objects only, as in v0.17
  ```

* `copy(store)` and `empty(store)` now throw an informative error. To copy an HDF5 object use
  `copy_object`.
* `delete!(store, path)` is now an alias for `delete_object`.
* `==` and `hash` remain identity-based.

## Other changes

* Julia 1.9 or later is required.
* The Dataspace implementation was refactored (#1104).
