module JuliaProjectBootstrap

using TOML
using UUIDs

const VERSION = v"0.1.0"

include("Validation.jl")
include("ProjectSpec.jl")
include("ProjectTemplates.jl")
include("ProjectGenerator.jl")

export version, ProjectSpec, validate_name, validate_destination,
       create_project, verify_project

version() = VERSION

end # module