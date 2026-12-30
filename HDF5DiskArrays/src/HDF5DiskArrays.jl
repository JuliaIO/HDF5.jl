"""
    HDF5DiskArrays

Provides [`HDF5DiskArrays.Dataset`](@ref), a wrapper around an `HDF5.Dataset` that
implements the [DiskArrays.jl](https://github.com/JuliaIO/DiskArrays.jl) interface.

`HDF5.Dataset{T,N}` is already an `AbstractArray{T,N}`, but indexing it generically reads
one element at a time. `HDF5DiskArrays.Dataset` additionally gets chunk-aware reads,
fancy/boolean-mask indexing, `view`, and chunk-aware broadcasting and reductions from
DiskArrays.jl. HDF5.jl itself does not depend on DiskArrays.jl, so loading HDF5.jl alone
is unaffected by DiskArrays.jl's method invalidations.
"""
module HDF5DiskArrays

using HDF5: HDF5
import DiskArrays

"""
    HDF5DiskArrays.Dataset{T,N} <: DiskArrays.AbstractDiskArray{T,N}
    HDF5DiskArrays.Dataset(dset::HDF5.Dataset)

A disk array backed by an HDF5 dataset. `T` and `N` are the element type and number of
dimensions of the underlying `HDF5.Dataset{T,N}`.

The wrapped dataset is available with `parent(dset)`. Closing a `HDF5DiskArrays.Dataset`
closes the wrapped dataset.
"""
struct Dataset{T,N} <: DiskArrays.AbstractDiskArray{T,N}
    parent::HDF5.Dataset{T,N}
end

"""
    HDF5DiskArrays.open_dataset(parent::Union{HDF5.File,HDF5.Group}, name::AbstractString; kwargs...)

Open the dataset `name` in `parent`, wrapped as a [`HDF5DiskArrays.Dataset`](@ref).
Keyword arguments are those of `HDF5.open_dataset`.
"""
open_dataset(parent, name::AbstractString; kwargs...) =
    Dataset(HDF5.open_dataset(parent, name; kwargs...))

Base.parent(dset::Dataset) = dset.parent

# HDF5.Dataset forwarding. `size`, `ndims` etc. query the file, as for `HDF5.Dataset`.
Base.size(dset::Dataset) = size(parent(dset))
Base.size(dset::Dataset, d::Integer) = size(parent(dset), d)
Base.close(dset::Dataset) = close(parent(dset))
Base.isvalid(dset::Dataset) = isvalid(parent(dset))
Base.read(dset::Dataset) = read(parent(dset))
Base.getindex(dset::Dataset) = parent(dset)[]
HDF5.name(dset::Dataset) = HDF5.name(parent(dset))
HDF5.file(dset::Dataset) = HDF5.file(parent(dset))
HDF5.datatype(dset::Dataset) = HDF5.datatype(parent(dset))
HDF5.dataspace(dset::Dataset) = HDF5.dataspace(parent(dset))
HDF5.attributes(dset::Dataset) = HDF5.attributes(parent(dset))
HDF5.ischunked(dset::Dataset) = HDF5.ischunked(parent(dset))
HDF5.get_chunk(dset::Dataset) = HDF5.get_chunk(parent(dset))
Base.show(io::IO, dset::Dataset) = (
    print(io, "HDF5DiskArrays.Dataset: "); show(io, parent(dset))
)

# `BlockRange` (strided/blocked hyperslab selections) is more general than DiskArrays'
# `readblock!` contract (unit ranges only), so hand those straight to HDF5.jl.
function Base.getindex(
    dset::Dataset, I::Vararg{Union{HDF5.BlockRange,AbstractRange{Int},Int,Colon}}
)
    if any(i -> i isa HDF5.BlockRange, I)
        return parent(dset)[I...]
    else
        return invoke(
            Base.getindex, Tuple{DiskArrays.AbstractDiskArray,Vararg{Any}}, dset, I...
        )
    end
end

### DiskArrays.jl interface ###

DiskArrays.readblock!(
    dset::Dataset{T,N}, aout, r::Vararg{AbstractUnitRange,N}
) where {T,N} = HDF5.read_block!(aout, parent(dset), r...)

DiskArrays.writeblock!(
    dset::Dataset{T,N}, ain, r::Vararg{AbstractUnitRange,N}
) where {T,N} = HDF5.write_block!(parent(dset), ain, r...)

DiskArrays.haschunks(dset::Dataset) =
    HDF5.ischunked(parent(dset)) ? DiskArrays.Chunked() : DiskArrays.Unchunked()

function DiskArrays.eachchunk(dset::Dataset)
    if HDF5.ischunked(parent(dset))
        return DiskArrays.GridChunks(size(dset), HDF5.get_chunk(parent(dset)))
    else
        # Contiguous and compact datasets have no chunk shape; use DiskArrays' estimate.
        return DiskArrays.estimate_chunksize(dset)
    end
end

end # module
