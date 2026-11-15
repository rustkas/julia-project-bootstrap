module JuliaProjectBootstrap

using TOML
using UUIDs

const VERSION = v"0.5.0"

include("Validation.jl")
include("ArgsParser.jl")
include("ProjectSpec.jl")
include("ProjectTemplates.jl")
include("DependencyVerify.jl")
include("ProjectGenerator.jl")

export version, ProjectSpec, validate_name, validate_destination,
       create_project, verify_project, parse_new_args

version() = VERSION

end # module