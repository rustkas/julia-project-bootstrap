# `ProjectSpec` — immutable description of a project to generate.
#
# Fields:
#   name          — validated Julia identifier
#   destination   — absolute path (parent / name)
#   version       — semver
#   uuid          — package UUID
#   initialize_git — whether to run `git init` (AutoGit)
#   profile       — named preset the spec was created with (kept for
#                   diagnostics; `environments` is authoritative)
#   environments  — the exact set of environments to generate; always
#                   non-empty and always contains `:test`
#
# `environments` is the only field that drives file generation.
# `profile` is informational: when the caller passes `environments`
# explicitly, `profile` records the label the caller supplied (or
# `:full` by default), but does not influence the resulting set.
struct ProjectSpec
    name::String
    destination::String
    version::VersionNumber
    uuid::UUID
    initialize_git::Bool
    profile::Symbol
    environments::Set{Symbol}
end

function ProjectSpec(
    name::AbstractString;
    parent::AbstractString = pwd(),
    version::VersionNumber = v"0.1.0",
    uuid::UUID = uuid4(),
    initialize_git::Bool = true,
    profile::Symbol = :full,
    environments::Union{Nothing,AbstractSet{Symbol}} = nothing,
)
    validate_name(name)
    validate_profile(profile)

    envs = environments === nothing ? copy(PROFILES[profile]) : Set{Symbol}(environments)
    validate_environments(envs)

    parent_path = abspath(parent)
    isdir(parent_path) || throw(ArgumentError("Parent directory does not exist: $parent_path"))
    destination = joinpath(parent_path, String(name))
    validate_destination(destination)
    return ProjectSpec(String(name), destination, version, uuid, initialize_git, profile, envs)
end