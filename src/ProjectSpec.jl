struct ProjectSpec
    name::String
    destination::String
    version::VersionNumber
    uuid::UUID
    initialize_git::Bool
    initialize_app::Bool
end

function ProjectSpec(
    name::AbstractString;
    parent::AbstractString = pwd(),
    version::VersionNumber = v"0.1.0",
    uuid::UUID = uuid4(),
    initialize_git::Bool = true,
    initialize_app::Bool = true,
)
    validate_name(name)
    parent_path = abspath(parent)
    isdir(parent_path) || throw(ArgumentError("Parent directory does not exist: $parent_path"))
    destination = joinpath(parent_path, String(name))
    validate_destination(destination)
    return ProjectSpec(String(name), destination, version, uuid, initialize_git, initialize_app)
end