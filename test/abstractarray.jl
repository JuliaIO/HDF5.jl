using HDF5
using Test

@testset "Dataset <: AbstractArray" begin
    fn = tempname()
    h5open(fn, "w") do f
        data = collect(reshape(1:12, 3, 4))
        f["m"] = data
        f["s"] = "hello"
        f["sc"] = 42
        d = create_dataset(f, "chunked", datatype(Int), (4, 5); chunk=(2, 2))

        @testset "type parameters" begin
            m = f["m"]
            @test m isa HDF5.Dataset{Int,2}
            @test m isa AbstractMatrix{Int}
            @test !(m isa HDF5.Dataset{Int,1})
            @test d isa HDF5.Dataset{Int,2}
            @test eltype(m) === Int
            @test ndims(m) == 2
            @test size(m) == (3, 4)
            @test axes(m) == (Base.OneTo(3), Base.OneTo(4))
            @test length(m) == 12
            # `eltype` is the normalized type that `read` returns, not the raw `Cstring`
            @test eltype(f["s"]) === String
            @test HDF5.normalized_jl_type(f["s"]) === String
            @test read(f["s"]) isa String
        end

        @testset "scalar dataset" begin
            s = f["sc"]
            @test s isa HDF5.Dataset{Int,0}
            @test size(s) == ()
            @test ndims(s) == 0
            @test s[] == 42
            @test read(s) == 42
        end

        @testset "generic AbstractArray operations" begin
            m = f["m"]
            @test sum(m) == sum(data)
            @test collect(m) == data
            @test Array(m) == data
            @test m == data
            @test m[2, 3] == data[2, 3]
            @test m[CartesianIndex(2, 3)] == data[2, 3]
            @test m[1:2, 2:3] == data[1:2, 2:3]
            @test first(m) == 1
            @test map(x -> 2x, m) == 2 .* data
            @test m .+ 1 == data .+ 1
            @test [x for x in m] == data
            @test copyto!(PermutedDimsArray(zeros(Int, 4, 3), (2, 1)), m) ==
                PermutedDimsArray(collect(data'), (2, 1))
        end

        @testset "existing HDF5.jl idioms still work" begin
            m = f["m"]
            @test m[] == data
            @test read(m) == data
            @test m[HDF5.BlockRange(; start=1, count=2), :] == data[1:2, :]
            d[:, :] = reshape(1:20, 4, 5)
            @test d[2:3, 1:2] == reshape(1:20, 4, 5)[2:3, 1:2]
            d[1:2, 1] = 9
            @test d[1:2, 1] == [9, 9]
            # `dset["attr"] = array` writes an attribute, not array data
            m["attr"] = [1, 2, 3]
            @test read_attribute(m, "attr") == [1, 2, 3]
            m["attr2"] = "text"
            @test read_attribute(m, "attr2") == "text"
            buf = zeros(Int, 3, 4)
            copyto!(buf, m)
            @test buf == data
            @test size(similar(m)) == (3, 4)
        end

        @testset "tree icon and show" begin
            @test occursin("HDF5.Dataset", sprint(show, f["m"]))
            @test occursin("HDF5.Dataset", sprint(show, MIME("text/plain"), f["m"]))
            @test HDF5._tree_icon(typeof(f["m"])) == HDF5._tree_icon(HDF5.Dataset)
        end
    end
    rm(fn; force=true)

    @testset "ambiguities" begin
        ambs = Test.detect_ambiguities(HDF5; recursive=true)
        # pre-existing, unrelated ambiguity between two `append!(::Filters.FilterPipeline, ...)`
        new_ambs = filter(
            ((m1, m2),) -> !(m1.name === :append! && m2.name === :append!), ambs
        )
        @test isempty(new_ambs)
    end
end
