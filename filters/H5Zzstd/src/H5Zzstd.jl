#=
Derived from https://github.com/aparamon/HDF5Plugin-Zstandard, zstd_h5plugin.c
Licensed under Apache License Version 2.0, see licenses/H5Zzstd_LICENSE.txt

The following license applies to the Julia port.
Copyright (c) 2021 Mark Kittisopikul and Howard Hughes Medical Institute. License MIT, see LICENSE.txt
=#
module H5Zzstd

using CodecZstd
import CodecZstd.LibZstd
using HDF5.API
import HDF5.Filters:
    Filter, filterid, register_filter, filterid, filtername, filter_func, filter_cfunc

const H5Z_FILTER_ZSTD = API.H5Z_filter_t(32015)
const zstd_name = "Zstandard compression: http://www.zstd.net"

export H5Z_filter_zstd, H5Z_FILTER_ZSTD, ZstdFilter

# cd_values First optional value is the compressor aggression
#           Default is CodecZstd.LibZstd.ZSTD_CLEVEL_DEFAULT
function H5Z_filter_zstd(
    flags::Cuint,
    cd_nelmts::Csize_t,
    cd_values::Ptr{Cuint},
    nbytes::Csize_t,
    buf_size::Ptr{Csize_t},
    buf::Ptr{Ptr{Cvoid}}
)::Csize_t
    inbuf = unsafe_load(buf)
    outbuf = C_NULL
    origSize = nbytes
    ret_value = Csize_t(0)

    try
        if flags & API.H5Z_FLAG_REVERSE != 0
            #decompresssion

            decompSize = LibZstd.ZSTD_getDecompressedSize(inbuf, origSize)
            if decompSize == 0
                error("zstd_h5plugin: Cannot retrieve decompressed chunk size")
            end
            allocSize = Csize_t(decompSize)
            outbuf = API.h5_allocate_memory(decompSize, false)
            if outbuf == C_NULL
                error(
                    "zstd_h5plugin: Cannot allocate memory for outbuf during decompression."
                )
            end
            decompSize = LibZstd.ZSTD_decompress(outbuf, decompSize, inbuf, origSize)
            API.h5_free_memory(inbuf)
            unsafe_store!(buf, outbuf)
            # `buf_size` is the size of the allocation behind `*buf`, which HDF5
            # may reuse for later chunks; it is not the number of valid bytes.
            unsafe_store!(buf_size, allocSize)
            outbuf = C_NULL
            ret_value = Csize_t(decompSize)
        else
            # compression

            if cd_nelmts > 0
                # the level is stored as an unsigned integer; reinterpret it so
                # that negative levels (faster at the cost of compression) are
                # preserved, as the C plugin does with `(int)cd_values[0]`
                aggression = unsafe_load(cd_values) % Cint
            else
                aggression = Cint(CodecZstd.LibZstd.ZSTD_CLEVEL_DEFAULT)
            end

            aggression = clamp(
                aggression, LibZstd.ZSTD_minCLevel(), LibZstd.ZSTD_maxCLevel()
            )

            compSize = LibZstd.ZSTD_compressBound(origSize)
            allocSize = Csize_t(compSize)
            outbuf = API.h5_allocate_memory(compSize, false)
            if outbuf == C_NULL
                error(
                    "zstd_h5plugin: Cannot allocate memory for outbuf during compression."
                )
            end

            compSize = LibZstd.ZSTD_compress(outbuf, compSize, inbuf, origSize, aggression)

            API.h5_free_memory(unsafe_load(buf))
            unsafe_store!(buf, outbuf)
            # `buf_size` must be the size of the allocation (`allocSize`), not the
            # compressed size: HDF5 may reuse the buffer for a larger chunk on the
            # strength of it (e.g. in `H5Ocopy`), overflowing the heap.
            unsafe_store!(buf_size, allocSize)
            outbuf = C_NULL
            ret_value = compSize
        end
    catch e
        #  "In the case of failure, the return value is 0 (zero) and all pointer arguments are left unchanged."
        ret_value = Csize_t(0)
        # Output Julia error via async so we do not task switch during callback
        @async @error "H5Zzstd Non-Fatal ERROR: " exception = (e, catch_backtrace())
    finally
        if outbuf != C_NULL
            API.h5_free_memory(outbuf)
        end
    end # try catch finally
    return Csize_t(ret_value)
end

# Filters Module

"""
    ZstdFilter(clevel)

Zstandard compression filter. `clevel` determines the compression level:
regular levels are 1 (fastest) to 22 (smallest); negative levels are faster
still at the cost of compression. Like the C plugin, the level is stored as
an unsigned integer, so `clevel % Cint` recovers a negative level.

# External Links
* [Zstandard HDF5 Filter ID 32015](https://github.com/HDFGroup/hdf5_plugins/blob/master/docs/RegisteredFilterPlugins.md#zstandard)
* [Zstandard HDF5 Plugin Repository (C code)](https://github.com/HDFGroup/hdf5_plugins/tree/master/ZSTD)
"""
struct ZstdFilter <: Filter
    clevel::Cuint
    ZstdFilter(clevel::Integer) = new(clevel % Cuint)
end
ZstdFilter() = ZstdFilter(CodecZstd.LibZstd.ZSTD_CLEVEL_DEFAULT)
Base.show(io::IO, f::ZstdFilter) = print(io, "ZstdFilter(", f.clevel % Cint, ")")

filterid(::Type{ZstdFilter}) = H5Z_FILTER_ZSTD
filtername(::Type{ZstdFilter}) = zstd_name
filter_func(::Type{ZstdFilter}) = H5Z_filter_zstd
filter_cfunc(::Type{ZstdFilter}) = @cfunction(
    H5Z_filter_zstd,
    Csize_t,
    (Cuint, Csize_t, Ptr{Cuint}, Csize_t, Ptr{Csize_t}, Ptr{Ptr{Cvoid}})
)

function __init__()
    register_filter(ZstdFilter)
end

end # module H5Zzstd
