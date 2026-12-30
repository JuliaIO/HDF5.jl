using Documenter
using HDF5
using H5Zblosc
using H5Zbzip2
using H5Zlz4
using H5Zzstd
using H5Zbitshuffle
using H5ZChunkCodecBzip2
using H5ZChunkCodecZstd
using H5ZzstdC
using MPI  # needed to generate docs for parallel HDF5 API

DocMeta.setdocmeta!(HDF5, :DocTestSetup, :(using HDF5); recursive=true)

makedocs(;
    sitename="HDF5.jl",
    modules=[
        HDF5,
        H5Zblosc,
        H5Zbzip2,
        H5Zlz4,
        H5Zzstd,
        H5Zbitshuffle,
        H5ZChunkCodecBzip2,
        H5ZChunkCodecZstd,
        H5ZzstdC
    ],
    authors="Mustafa Mohamad <mus-m@outlook.com> and contributors",
    format=Documenter.HTML(;
        prettyurls=get(ENV, "CI", "false") == "true",
        canonical="https://JuliaIO.github.io/HDF5.jl",
        assets=String[],
        sidebar_sitename=false,
        # api_bindings.md will be large, consider splitting it up
        size_threshold_ignore=["api_bindings.md"]
    ),
    pages=[
        "Home" => "index.md",
        "Upgrading to v0.18" => "upgrading.md",
        "Interface" => [
            "interface/configuration.md",
            "interface/files.md",
            "interface/groups.md",
            "interface/dataspaces.md",
            "interface/dataset.md",
            "interface/attributes.md",
            "interface/properties.md",
            "interface/filters.md",
            "interface/objects.md",
        ],
        "mpi.md",
        "Low-level library bindings" => "api_bindings.md",
        "Additional Resources" => "resources.md",
    ]
)

deploydocs(; repo="github.com/JuliaIO/HDF5.jl.git", push_preview=true)
