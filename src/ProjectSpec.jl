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

# Build a `ProjectSpec` for an **existing** project on disk (0.9.1).
#
# The keyword `ProjectSpec(...)` constructor is for *creation*: it calls
# `validate_destination` and rejects an already-existing path. That leaves
# no public way to call `verify_project` on a real, existing project.
# `load_spec(path)` fills that gap: it reads `Project.toml`,
# reconstructs the spec, and returns it. It is intentionally a *separate*
# function, not a flag on the constructor, because "create new" and
# "read existing" are different operations.
#
# Reconstruction rules:
#   * `name`/`uuid`/`version` — read directly from `Project.toml`
#   * `environments` — known entries from `[workspace].projects`; any
#     unknown entry is dropped here and left for `verify_project` to
#     flag via its exact-membership check (so `load_spec` never *hides*
#     a corrupted workspace)
#   * `scaffold` — `:scientific` iff any of `experiments/`, `data/`,
#     `results/` exists; `:none` otherwise (partial removal of a
#     scientific scaffold still yields `:scientific`, so the error is
#     a specific "Missing expected file" from `verify_project`, not a
#     generic "Unexpected directory")
#   * `initialize_git` — `false` (irrelevant for verification; the
#     directory already exists, `create_project` would not be called)
#   * `profile` — `:full` (diagnostic only; `environments` is
#     authoritative)
function load_spec(path::AbstractString)
    validate_existing_destination(path)
    dest = abspath(path)

    proj = TOML.parsefile(joinpath(dest, "Project.toml"))
    proj isa AbstractDict ||
        error("$dest/Project.toml must be a TOML table, got $(typeof(proj))")
    for key in ("name", "uuid", "version")
        haskey(proj, key) ||
            error("$dest/Project.toml missing required key \"$key\"")
        proj[key] isa AbstractString ||
            error("$dest/Project.toml: \"$key\" must be a string, got $(typeof(proj[key]))")
    end

    ws = get(get(proj, "workspace", Dict{String,Any}()), "projects", Any[])
    ws isa AbstractVector ||
        error("$dest/Project.toml [workspace].projects must be an array, got $(typeof(ws))")
    envs = Set{Symbol}()
    for e in ws
        e isa AbstractString ||
            error("$dest/Project.toml [workspace].projects entries must be strings, got $(typeof(e))")
        sym = Symbol(e)
        sym in VALID_ENVIRONMENTS && push!(envs, sym)
    end

    has_scaffold_dirs =
        isdir(joinpath(dest, "experiments")) ||
        isdir(joinpath(dest, "data")) ||
        isdir(joinpath(dest, "results"))
    scaffold = has_scaffold_dirs ? :scientific : :none

    return ProjectSpec(
        String(proj["name"]),
        dest,
        VersionNumber(proj["version"]),
        UUID(proj["uuid"]),
        false,       # initialize_git
        :full,       # profile (diagnostic only)
        envs,
        scaffold,
    )
end