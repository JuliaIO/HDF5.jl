using HDF5
using HDF5DiskArrays
using DiskArrays
using Test

@testset "HDF5DiskArrays" begin
    fn = tempname()

    @testset "type identity" begin
        h5open(fn, "w") do f
            h = create_dataset(f, "int_chunked", datatype(Int), (4, 5); chunk=(2, 2))
            d = HDF5DiskArrays.Dataset(h)
            @test d isa HDF5DiskArrays.Dataset{Int,2}
            @test d isa DiskArrays.AbstractDiskArray{Int,2}
            @test d isa AbstractArray{Int,2}
            @test parent(d) === h
            @test eltype(d) === Int
            @test ndims(d) == 2
            @test size(d) == (4, 5)
            @test !(h isa DiskArrays.AbstractDiskArray)

            f["str"] = "hello"
            @test eltype(HDF5DiskArrays.open_dataset(f, "str")) === String
        end
    end

    @testset "round-trip read/write, chunked and contiguous" begin
        h5open(fn, "w") do f
            data = reshape(1:20, 4, 5)
            d = HDF5DiskArrays.Dataset(
                create_dataset(f, "chunked", datatype(Int), (4, 5); chunk=(2, 2))
            )
            d[:, :] = data
            @test d[:, :] == data
            @test d[1:2, 1:2] == data[1:2, 1:2]
            @test parent(d)[2:3, 2:3] == data[2:3, 2:3]

            d2 = HDF5DiskArrays.Dataset(
                create_dataset(f, "contig", datatype(Float64), (10,))
            )
            d2[:] = collect(1.0:10.0)
            @test d2[:] == collect(1.0:10.0)

            d3 = HDF5DiskArrays.Dataset(
                create_dataset(f, "compact", datatype(Int), (5,); layout=:compact)
            )
            d3[:] = collect(1:5)
            @test d3[:] == collect(1:5)
        end
    end

    @testset "eachchunk / haschunks" begin
        h5open(fn, "r") do f
            d = HDF5DiskArrays.open_dataset(f, "chunked")
            @test DiskArrays.haschunks(d) isa DiskArrays.Chunked
            @test size(DiskArrays.eachchunk(d)) == HDF5.get_num_chunks_per_dim(parent(d))
            @test DiskArrays.haschunks(HDF5DiskArrays.open_dataset(f, "contig")) isa
                DiskArrays.Unchunked
        end
    end

    @testset "fancy indexing, views and reductions" begin
        h5open(fn, "r") do f
            d = HDF5DiskArrays.open_dataset(f, "chunked")
            mask = falses(4, 5)
            mask[1, 1] = true
            mask[3, 4] = true
            @test sort(d[mask]) == sort([d[1, 1], d[3, 4]])
            idxs = [CartesianIndex(1, 1), CartesianIndex(2, 2)]
            @test d[idxs] == [d[1, 1], d[2, 2]]
            @test view(d, 1:2, :) == d[1:2, :]
            @test sum(d) == sum(1:20)
            @test collect(d) == reshape(1:20, 4, 5)
        end
        h5open(fn, "r+") do f
            d = HDF5DiskArrays.open_dataset(f, "contig")
            d[:] .= 2.0
            @test all(==(2.0), d[:])
        end
    end

    @testset "BlockRange and whole-dataset read" begin
        h5open(fn, "r") do f
            d = HDF5DiskArrays.open_dataset(f, "chunked")
            @test d[HDF5.BlockRange(; start=1, count=2), :] == reshape(1:20, 4, 5)[1:2, :]
            @test d[] == reshape(1:20, 4, 5)
            @test read(d) == reshape(1:20, 4, 5)
        end
    end

    @testset "scalar-fill assignment" begin
        h5open(fn, "r+") do f
            d = HDF5DiskArrays.Dataset(create_dataset(f, "fillme", datatype(Int), (5,)))
            d[1:3] = 5
            d[4:5] = 7
            @test d[:] == [5, 5, 5, 7, 7]
        end
    end

    @testset "scalar dataset and closing" begin
        h5open(fn, "r+") do f
            f["scalar"] = 42
            d = HDF5DiskArrays.open_dataset(f, "scalar")
            @test size(d) == ()
            @test ndims(d) == 0
            @test d[] == 42
            @test isvalid(d)
            close(d)
            @test !isvalid(d)
        end
    end

    @testset "show" begin
        h5open(fn, "r") do f
            d = HDF5DiskArrays.open_dataset(f, "chunked")
            @test occursin("HDF5DiskArrays.Dataset", sprint(show, d))
        end
    end

    @testset "ambiguities" begin
        @test isempty(Test.detect_ambiguities(HDF5DiskArrays))
    end
end
