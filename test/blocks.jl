using HDF5
using Test

@testset "read_block!/write_block!" begin
    fn = tempname()
    h5open(fn, "w") do f
        @testset "normalized_jl_type" begin
            @test HDF5.normalized_jl_type(Int) === Int
            @test HDF5.normalized_jl_type(Cstring) === String
            @test HDF5.normalized_jl_type(HDF5.FixedString{4,0}) === String
            @test HDF5.normalized_jl_type(HDF5.VariableArray{Int32}) === Vector{Int32}
            f["str"] = "hello"
            f["int"] = [1, 2, 3]
            @test HDF5.normalized_jl_type(f["str"]) === String
            @test HDF5.normalized_jl_type(f["int"]) === Int
        end

        @testset "chunked round trip" begin
            data = reshape(1:20, 4, 5)
            d = create_dataset(f, "chunked", datatype(Int), (4, 5); chunk=(2, 2))
            HDF5.write_block!(d, data, 1:4, 1:5)
            out = zeros(Int, 2, 3)
            @test HDF5.read_block!(out, d, 2:3, 1:3) === out
            @test out == data[2:3, 1:3]
            HDF5.write_block!(d, [100 200], 1:1, 1:2)
            @test d[1, 1:2] == [100, 200]
        end

        @testset "scalar fill broadcasts to the block" begin
            d = create_dataset(f, "fill", datatype(Int), (5,))
            HDF5.write_block!(d, 7, 1:5)
            @test d[:] == fill(7, 5)
            HDF5.write_block!(d, fill(9, 1), 2:3)
            @test d[:] == [7, 9, 9, 7, 7]
        end

        @testset "strings" begin
            d = create_dataset(f, "strs", datatype(String), (3,))
            HDF5.write_block!(d, ["a", "bb", "ccc"], 1:3)
            out = Vector{String}(undef, 2)
            HDF5.read_block!(out, d, 2:3)
            @test out == ["bb", "ccc"]
        end

        @testset "scalar dataset" begin
            f["scalar"] = 42
            d = f["scalar"]
            out = zeros(Int)
            HDF5.read_block!(out, d)
            @test out[] == 42
            HDF5.write_block!(d, fill(43))
            @test read(d) == 43
        end

        @testset "BlockRange checkindex" begin
            r = HDF5.BlockRange(; start=1, stride=2, count=3)
            @test checkindex(Bool, 1:6, r)
            @test !checkindex(Bool, 1:4, r)
        end
    end
    rm(fn; force=true)
end
