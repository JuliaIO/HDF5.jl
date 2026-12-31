using HDF5, Test

@testset "h5a_iterate" begin
    filename = tempname()
    f = h5open(filename, "w")

    write_attribute(f, "a", 1)
    write_attribute(f, "b", 2)

    # iterate over attributes
    names = String[]
    @test HDF5.API.h5a_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        push!(names, unsafe_string(name))
        return false
    end == 2
    @test names == ["a", "b"]

    # iterate over attributes in reverse
    names = String[]
    @test HDF5.API.h5a_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_DEC
    ) do loc, name, info
        push!(names, unsafe_string(name))
        return false
    end == 2
    @test names == ["b", "a"]

    # only iterate once
    names = String[]
    @test HDF5.API.h5a_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        push!(names, unsafe_string(name))
        return true
    end == 1
    @test names == ["a"]

    # Julia error
    #=
    @test_throws AssertionError HDF5.API.h5a_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        @assert false
    end

    # HDF5 error
    @test_throws HDF5.API.H5Error HDF5.API.h5a_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        return -1
    end
    =#
end

@testset "h5l_iterate" begin
    filename = tempname()
    f = h5open(filename, "w")

    create_group(f, "a")
    create_group(f, "b")

    # iterate over groups
    names = String[]
    @test HDF5.API.h5l_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        push!(names, unsafe_string(name))
        return false
    end == 2
    @test names == ["a", "b"]

    # iterate over attributes in reverse
    names = String[]
    @test HDF5.API.h5l_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_DEC
    ) do loc, name, info
        push!(names, unsafe_string(name))
        return false
    end == 2
    @test names == ["b", "a"]

    # only iterate once
    names = String[]
    @test HDF5.API.h5l_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        push!(names, unsafe_string(name))
        return true
    end == 1
    @test names == ["a"]

    #=
    # HDF5 error
    @test_throws HDF5.API.H5Error HDF5.API.h5l_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        return -1
    end

    # Julia error
    @test_throws AssertionError HDF5.API.h5l_iterate(
        f, HDF5.API.H5_INDEX_NAME, HDF5.API.H5_ITER_INC
    ) do loc, name, info
        @assert false
    end
    =#
end

@testset "h5dchunk_iter" begin
    @test convert(HDF5.API.H5_iter_t, 0) == HDF5.API.H5_ITER_CONT
    @test convert(HDF5.API.H5_iter_t, 1) == HDF5.API.H5_ITER_STOP
    @test convert(HDF5.API.H5_iter_t, -1) == HDF5.API.H5_ITER_ERROR
end

# Must be a top-level function: @cfunction closures are unsupported on ARM
h5z_class3_test_filter(flags, cd_nelmts, cd_values, nbytes, buf_size, buf) = nbytes

@testset "H5Z_class_t layouts" begin
    API = HDF5.API
    # H5Z_class3_t is H5Z_class2_t followed by a 64-bit feature flags field
    @test API.H5Z_class2_t === API.H5Z_class_t
    @test fieldnames(API.H5Z_class3_t)[1:(end - 1)] == fieldnames(API.H5Z_class_t)
    @test fieldnames(API.H5Z_class3_t)[end] === :feature_flags
    @test fieldtype(API.H5Z_class3_t, :feature_flags) === UInt64
    @test all(
        fieldoffset(API.H5Z_class3_t, i) == fieldoffset(API.H5Z_class_t, i) for
        i in 1:fieldcount(API.H5Z_class_t)
    )
    @test fieldoffset(API.H5Z_class3_t, fieldcount(API.H5Z_class3_t)) ==
        sizeof(API.H5Z_class_t)
    @test sizeof(API.H5Z_class3_t) == sizeof(API.H5Z_class_t) + sizeof(UInt64)

    filter_fn = @cfunction(
        h5z_class3_test_filter,
        Csize_t,
        (Cuint, Csize_t, Ptr{Cuint}, Csize_t, Ptr{Csize_t}, Ptr{Ptr{Cvoid}})
    )
    name = "H5Z_class3_t test filter"
    id = API.H5Z_filter_t(40003)
    cls3 = API.H5Z_class3_t(
        API.H5Z_CLASS_T_VERS_3,
        id,
        1,
        1,
        pointer(name),
        C_NULL,
        C_NULL,
        Base.unsafe_convert(Ptr{Cvoid}, filter_fn),
        API.H5Z_FEAT_FILTER_THREADSAFE
    )
    GC.@preserve name filter_fn begin
        if API._libhdf5_build_ver >= v"2.3"
            @test !API.h5z_filter_avail(id)
            API.h5z_register(cls3)
            @test API.h5z_filter_avail(id)
            API.h5z_unregister(id)
            @test !API.h5z_filter_avail(id)
        else
            # libhdf5 < 2.3.0 does not know the H5Z_class3_t version
            @test_throws HDF5.API.H5Error API.h5z_register(cls3)
        end
    end
end
