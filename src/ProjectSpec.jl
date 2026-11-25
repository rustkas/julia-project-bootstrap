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
#   scaffold      — additional project structure beyond Pkg environments;
#                   `:none` (default) or `:scientific` (0.9.0)
#
# `environments` drives Pkg Workspace membership: every environment is a
# Pkg member, appears in `[workspace].projects`, and has its own
# `Project.toml`. `scaffold` is a separate dimension: it adds ordinary
# project directories (`experiments/`, `data/`, `results/` for
# `:scientific`) that are NOT Pkg environments and do NOT appear in
# `[workspace].projects`.
#
# `environments` and `scaffold` are independent: setting one never
# changes the other. `profile` is informational: when the caller passes
# `environments` explicitly, `profile` records the label the caller
# supplied (or `:full` by default), but does not influence the resulting
# set.
struct ProjectSpec
    name::String
    destination::String
    version::VersionNumber
    uuid::UUID
    initialize_git::Bool
    profile::Symbol
    environments::Set{Symbol}
    scaffold::Symbol
end

function ProjectSpec(
    name::AbstractString;
    parent::AbstractString = pwd(),
    version::VersionNumber = v"0.1.0",
    uuid::UUID = uuid4(),
    initialize_git::Bool = true,
    profile::Symbol = :full,
    environments::Union{Nothing,AbstractSet{Symbol}} = nothing,
    scaffold::Symbol = :none,
)
    validate_name(name)
    validate_profile(profile)
    validate_scaffold(scaffold)

    envs = environments === nothing ? copy(PROFILES[profile]) : Set{Symbol}(environments)
    validate_environments(envs)

    parent_path = abspath(parent)
    isdir(parent_path) || throw(ArgumentError("Parent directory does not exist: $parent_path"))
    destination = joinpath(parent_path, String(name))
    validate_destination(destination)
    return ProjectSpec(String(name), destination, version, uuid,
                       initialize_git, profile, envs, scaffold)
end