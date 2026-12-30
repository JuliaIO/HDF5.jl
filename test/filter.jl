using HDF5
using HDF5.Filters
import HDF5.Filters.Registered
using Test
using H5Zblosc, H5Zlz4, H5Zbzip2, H5Zzstd
using Preferences

@static if VERSION >= v"1.6"
    using H5Zbitshuffle
end

using HDF5.Filters: ExternalFilter, isavailable, isencoderenabled, isdecoderenabled

@testset "filter" begin

    # Create a new file
    fn = tempname()

    # Create test data
    data = rand(1000, 1000)

    # Open temp file for writing
    f = h5open(fn, "w")

    # Create datasets
    dsdeflate = create_dataset(
        f, "deflate", datatype(data), dataspace(data); chunk=(100, 100), deflate=3
    )

    dsshufdef = create_dataset(
        f,
        "shufdef",
        datatype(data),
        dataspace(data);
        chunk=(100, 100),
        shuffle=true,
        deflate=3
    )

    dsfiltdef = create_dataset(
        f,
        "filtdef",
        datatype(data),
        dataspace(data);
        chunk=(100, 100),
        filters=Filters.Deflate(3)
    )

    dsfiltshufdef = create_dataset(
        f,
        "filtshufdef",
        datatype(data),
        dataspace(data);
        chunk=(100, 100),
        filters=[Filters.Shuffle(), Filters.Deflate(3)]
    )

    # Write data
    write(dsdeflate, data)
    write(dsshufdef, data)
    write(dsfiltdef, data)
    write(dsfiltshufdef, data)

    # Test compression filters

    compressionFilters = Dict(
        "blosc" => BloscFilter,
        "bzip2" => Bzip2Filter,
        "lz4" => Lz4Filter,
        "zstd" => ZstdFilter,
    )

    for (name, filter) in compressionFilters
        ds = create_dataset(
            f, name, datatype(data), dataspace(data); chunk=(100, 100), filters=filter()
        )
        write(ds, data)

        ds = create_dataset(
            f,
            "shuffle+" * name,
            datatype(data),
            dataspace(data);
            chunk=(100, 100),
            filters=[Filters.Shuffle(), filter()]
        )
        write(ds, data)
    end

    # negative Zstandard levels are faster at the cost of compression
    ds = create_dataset(
        f,
        "zstd_negative",
        datatype(data),
        dataspace(data);
        chunk=(100, 100),
        filters=ZstdFilter(-3)
    )
    write(ds, data)

    ds = create_dataset(
        f,
        "blosc_bitshuffle",
        datatype(data),
        dataspace(data);
        chunk=(100, 100),
        filters=BloscFilter(; shuffle=H5Zblosc.BITSHUFFLE)
    )

    write(ds, data)

    function extra_bitshuffle()
        ds = create_dataset(
            f,
            "bitshuffle_lz4",
            datatype(data),
            dataspace(data);
            chunk=(100, 100),
            filters=BitshuffleFilter(; compressor=:lz4)
        )

        write(ds, data)

        ds = create_dataset(
            f,
            "bitshuffle_zstd",
            datatype(data),
            dataspace(data);
            chunk=(100, 100),
            filters=BitshuffleFilter(; compressor=:zstd, comp_level=5)
        )

        write(ds, data)

        ds = create_dataset(
            f,
            "bitshuffle_plain",
            datatype(data),
            dataspace(data);
            chunk=(100, 100),
            filters=BitshuffleFilter()
        )

        write(ds, data)
    end

    @static VERSION >= v"1.6" ? extra_bitshuffle() : nothing

    # Close and re-open file for reading
    close(f)
    f = h5open(fn)

    try

        # Read datasets and test for equality
        for name in keys(f)
            ds = f[name]
            @testset "$name" begin
                @debug "Filter Dataset" HDF5.name(ds)
                @test ds[] == data
                filters = HDF5.get_create_properties(ds).filters
                if startswith(name, "shuffle+")
                    @test filters[1] isa Shuffle
                    @test filters[2] isa compressionFilters[name[9:end]]
                elseif name == "zstd_negative"
                    @test filters[1] isa ZstdFilter
                    @test filters[ZstdFilter].clevel % Cint == -3
                    @test repr(filters[ZstdFilter]) == "ZstdFilter(-3)"
                elseif haskey(compressionFilters, name) || name == "blosc_bitshuffle"
                    name = replace(name, r"_.*" => "")
                    @test filters[1] isa compressionFilters[name]
                end

                if v"1.12.3" ≤ HDF5.API._libhdf5_build_ver
                    infos = HDF5.get_chunk_info_all(ds)
                    filter_masks = [info.filter_mask for info in infos]
                    @test only(unique(filter_masks)) === UInt32(0)
                end
            end
        end
    finally
        close(f)
    end

    # Test that reading a dataset with a missing filter has an informative error message.
    h5open(fn, "w") do f
        data = zeros(100, 100)
        ds = create_dataset(
            f,
            "data",
            datatype(data),
            dataspace(data);
            chunk=(100, 100),
            filters=Lz4Filter()
        )
        write(ds, data)
        close(ds)
    end
    HDF5.API.h5z_unregister(Filters.filterid(H5Zlz4.Lz4Filter))
    h5open(fn) do f
        filter_name = Filters.filtername(H5Zlz4.Lz4Filter)
        filter_id = Filters.filterid(H5Zlz4.Lz4Filter)
        @test_throws(
            ErrorException("""
                           filter missing, filter id: $filter_id name: $filter_name
                           Try running `import H5Zlz4` to install this filter.
                           """),
            read(f["data"])
        )
        HDF5.Filters.register_filter(H5Zlz4.Lz4Filter)
    end

    # Issue #896 and https://github.com/JuliaIO/HDF5.jl/issues/285#issuecomment-1002243321
    # Create an ExternalFilter from a Tuple
    h5open(fn, "w") do f
        data = rand(UInt8, 512, 16, 512)
        # Tuple of integers should become an Unknown Filter
        ds, dt = create_dataset(
            f, "data", data; chunk=(256, 1, 256), filter=(H5Z_FILTER_BZIP2, 0)
        )
        # Tuple of Filters should get pushed into the pipeline one by one
        dsfiltshufdef = create_dataset(
            f,
            "filtshufdef",
            datatype(data),
            dataspace(data);
            chunk=(128, 4, 128),
            filters=(Filters.Shuffle(), Filters.Deflate(3))
        )
        write(ds, data)
        close(ds)
        write(dsfiltshufdef, data)
        close(dsfiltshufdef)
    end

    h5open(fn, "r") do f
        @test f["data"][] == data
        @test f["filtshufdef"][] == data
    end

    # Filter Pipeline test for ExternalFilter
    FILTERS_backup = copy(HDF5.Filters.FILTERS)
    empty!(HDF5.Filters.FILTERS)
    h5open(fn, "w") do f
        data = collect(1:128)
        filter = ExternalFilter(
            H5Z_FILTER_LZ4, 0, Cuint[0, 2, 4, 6, 8, 10], "Unknown LZ4", 0
        )
        ds, dt = create_dataset(f, "data", data; chunk=(32,), filters=filter)
        dcpl = HDF5.get_create_properties(ds)
        pipeline = HDF5.Filters.FilterPipeline(dcpl)
        @test pipeline[1].data == filter.data
    end
    merge!(HDF5.Filters.FILTERS, FILTERS_backup)

    @test HDF5.API.h5z_filter_avail(HDF5.API.H5Z_FILTER_DEFLATE)
    @test HDF5.API.h5z_filter_avail(HDF5.API.H5Z_FILTER_FLETCHER32)
    @test HDF5.API.h5z_filter_avail(HDF5.API.H5Z_FILTER_NBIT)
    @test HDF5.API.h5z_filter_avail(HDF5.API.H5Z_FILTER_SCALEOFFSET)
    @test HDF5.API.h5z_filter_avail(HDF5.API.H5Z_FILTER_SHUFFLE)
    if !Preferences.has_preference(HDF5, "libhdf5")
        if HDF5.API.h5_get_libversion() < v"1.14"
            @test_broken HDF5.API.h5z_filter_avail(HDF5.API.H5Z_FILTER_SZIP)
        else
            @test HDF5.API.h5z_filter_avail(HDF5.API.H5Z_FILTER_SZIP)
        end
    end
    @test HDF5.API.h5z_filter_avail(H5Z_FILTER_BZIP2)
    @test HDF5.API.h5z_filter_avail(H5Z_FILTER_LZ4)
    @test HDF5.API.h5z_filter_avail(H5Z_FILTER_ZSTD)
    @test HDF5.API.h5z_filter_avail(H5Z_FILTER_BLOSC)

    # Test the RegisteredFilter module for filters we know to be loaded
    reg_loaded = [
        Registered.BZIP2Filter,
        Registered.LZ4Filter,
        Registered.ZstandardFilter,
        Registered.BLOSCFilter
    ]
    for func in reg_loaded
        f = func()
        @test HDF5.API.h5z_filter_avail(f)
        @test (Filters.filterid(f) => func) in Registered.available_registered_filters()
        @test func(HDF5.API.H5Z_FLAG_OPTIONAL) isa ExternalFilter
        @test func(
            HDF5.API.H5Z_FLAG_OPTIONAL, Cuint[], HDF5.API.H5Z_FILTER_CONFIG_ENCODE_ENABLED
        ) isa ExternalFilter
    end
    HDF5.API.h5z_unregister(H5Z_FILTER_LZ4)
    HDF5.Filters.register_filter(H5Zlz4.Lz4Filter)
    @test isavailable(H5Z_FILTER_LZ4)
    @test isavailable(Lz4Filter)
    @test isencoderenabled(H5Z_FILTER_LZ4)
    @test isdecoderenabled(H5Z_FILTER_LZ4)
    @test isencoderenabled(Lz4Filter)
    @test isdecoderenabled(Lz4Filter)
end # @testset "filter"

@testset "H5Zzstd buf_size is the allocated size" begin
    # HDF5 may reuse *buf for a larger chunk if buf_size is large enough, so
    # buf_size must be the allocation size, not the compressed size.
    nbytes = 1 << 16
    inbuf = Libc.calloc(nbytes, 1) # highly compressible
    bufref = Ref{Ptr{Cvoid}}(inbuf)
    szref = Ref{Csize_t}(nbytes)
    cd = Cuint[3]
    GC.@preserve bufref szref cd begin
        n = H5Zzstd.H5Z_filter_zstd(
            Cuint(0),
            Csize_t(1),
            pointer(cd),
            Csize_t(nbytes),
            Base.unsafe_convert(Ptr{Csize_t}, szref),
            Base.unsafe_convert(Ptr{Ptr{Cvoid}}, bufref)
        )
        @test 0 < n < 1000
        @test szref[] >= n
        @test szref[] == H5Zzstd.LibZstd.ZSTD_compressBound(nbytes)
        n2 = H5Zzstd.H5Z_filter_zstd(
            Cuint(HDF5.API.H5Z_FLAG_REVERSE),
            Csize_t(1),
            pointer(cd),
            n,
            Base.unsafe_convert(Ptr{Csize_t}, szref),
            Base.unsafe_convert(Ptr{Ptr{Cvoid}}, bufref)
        )
        @test n2 == nbytes
        @test szref[] >= n2
        Libc.free(bufref[])
    end
end

@testset "copy_object of an open zstd-compressed dataset" begin
    x = Float32[k % 3 for i in 1:224, j in 1:222, k in 1:41]
    src, dst = tempname(), tempname()
    try
        h5open(src, "w") do f
            d = create_dataset(
                f,
                "x",
                Float32,
                size(x);
                chunk=(224, 222, 5),
                filters=[HDF5.Filters.Shuffle(), ZstdFilter(3)]
            )
            write(d, x)
        end
        for _ in 1:3
            h5open(src, "r") do f
                d = f["x"]
                read(d) # d stays open with its chunks in the cache
                h5open(o -> HDF5.copy_object(f, "x", o, "x"), dst, "w")
            end
            foreach(n -> Libc.free(Libc.malloc(n)), 1:997:200_000)
        end
        @test h5open(f -> read(f["x"]), dst, "r") == x
    finally
        rm(src; force=true)
        rm(dst; force=true)
    end
end

@testset "H5Zlz4 buf_size is the allocated size" begin
    nbytes = 1 << 16
    bufref = Ref{Ptr{Cvoid}}(Libc.calloc(nbytes, 1))
    szref = Ref{Csize_t}(nbytes)
    cd = Cuint[0]
    GC.@preserve bufref szref cd begin
        pb = Base.unsafe_convert(Ptr{Ptr{Cvoid}}, bufref)
        ps = Base.unsafe_convert(Ptr{Csize_t}, szref)
        n = H5Zlz4.H5Z_filter_lz4(
            Cuint(0), Csize_t(1), pointer(cd), Csize_t(nbytes), ps, pb
        )
        @test 0 < n < nbytes
        @test szref[] > n
        n2 = H5Zlz4.H5Z_filter_lz4(
            Cuint(HDF5.API.H5Z_FLAG_REVERSE), Csize_t(1), pointer(cd), n, ps, pb
        )
        @test n2 == nbytes
        @test szref[] >= n2
        Libc.free(bufref[])
    end
end
