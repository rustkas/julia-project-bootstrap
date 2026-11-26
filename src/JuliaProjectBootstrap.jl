module JuliaProjectBootstrap

using TOML
using UUIDs

const VERSION = v"0.9.0"

include("Validation.jl")
include("ArgsParser.jl")
include("ProjectSpec.jl")
include("ProjectTemplates.jl")
include("DependencyVerify.jl")
include("ProjectGenerator.jl")

export version, ProjectSpec, load_spec, PROFILES,
       validate_name, validate_destination,
       validate_profile, validate_environments, validate_scaffold,
       create_project, verify_project, parse_new_args

version() = VERSION

end # module