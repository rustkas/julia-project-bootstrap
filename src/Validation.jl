const RESERVED_NAMES = (
    "baremodule", "begin", "break", "catch", "const", "continue",
    "do", "else", "elseif", "end", "export", "false", "finally",
    "for", "function", "global", "if", "import", "let", "local",
    "macro", "module", "mutable", "primitive", "public", "quote",
    "return", "struct", "true", "try", "using", "where", "while"
)

function validate_name(name::AbstractString)
    value = String(name)
    isempty(value) && throw(ArgumentError("Project name cannot be empty"))
    occursin(r"^[A-Za-z][A-Za-z0-9_]*$", value) || throw(ArgumentError(
        "Invalid project name: $value. Use ASCII letters, digits and underscores; " *
        "the first character must be a letter."
    ))
    value in RESERVED_NAMES && throw(ArgumentError(
        "Project name is a reserved Julia keyword: $value"
    ))
    return true
end

function validate_destination(destination::AbstractString)
    path   = abspath(destination)
    parent = dirname(path)
    isdir(parent) || throw(ArgumentError("Parent directory does not exist: $parent"))
    ispath(path)  && throw(ArgumentError("Destination already exists: $path"))
    return true
end

# 0.9.1: mirror check for an existing directory, used by `load_spec`.
# Deliberately *minimal*: only checks that the directory exists and has a
# `Project.toml`. Full structural validation is `verify_project`'s job —
# `load_spec` builds a `ProjectSpec` for an existing project so that
# `verify_project` can be called from outside the generator.
function validate_existing_destination(destination::AbstractString)
    path = abspath(destination)
    isdir(path) || throw(ArgumentError("Destination does not exist: $path"))
    isfile(joinpath(path, "Project.toml")) ||
        throw(ArgumentError("Not a Julia project (missing Project.toml): $path"))
    return true
end

# ---------- Project profiles and environments (0.7.0) ----------
#
# Every project has a non-empty set of environments. `:test` is mandatory
# in all profiles — a Julia package without tests is out of scope for
# this generator. Profiles are named presets over the same set of
# environments; users override them via `environments=...` in
# `ProjectSpec` or `--env` on the CLI (see TZ 0.7.0 §4.1, §5.1).

const VALID_ENVIRONMENTS = (:test, :docs, :benchmarks, :app)

# Internal source of truth for `PROFILES` (0.8.0). Immutable NamedTuple
# of `Symbol => Tuple{Symbol,...}` — the registry below wraps it so that
# external mutation attempts cannot reach the canonical table.
#
# Audit for 0.8.0 (grep across src/, test/, JuliaProjectBootstrapCLI/src/):
# the project only uses `haskey`, `keys`, `length`, `getindex`, and
# `copy(getindex(...))`. No iteration / `pairs` / `values` / `get` in the
# codebase. `ProfileRegistry` nevertheless implements Dict-compatible
# `iterate` / `get`, so that user code written against 0.7.0's
# `Dict{Symbol,Set{Symbol}}` keeps working.
const _PROFILE_ENVIRONMENTS = (
    full       = (:test, :docs, :benchmarks, :app),
    package    = (:test,),
    scientific = (:test, :docs, :benchmarks),
    cli        = (:test, :app),
)

# Read-only registry of named profiles. `getindex` returns a **fresh**
# `Set{Symbol}` on every access, so `push!(PROFILES[:package], :docs)`
# mutates a throwaway copy — the registry itself is unchanged. Attempts
# to reassign or delete entries (`PROFILES[:x] = ...`,
# `delete!(PROFILES, :x)`) throw `MethodError`.
struct ProfileRegistry
    data::typeof(_PROFILE_ENVIRONMENTS)
end

const PROFILES = ProfileRegistry(_PROFILE_ENVIRONMENTS)

Base.haskey(r::ProfileRegistry, k::Symbol) = haskey(r.data, k)
Base.keys(r::ProfileRegistry)              = keys(r.data)
Base.length(r::ProfileRegistry)            = length(r.data)

function Base.getindex(r::ProfileRegistry, k::Symbol)
    haskey(r.data, k) || throw(KeyError(k))
    return Set{Symbol}(r.data[k])
end

function Base.get(r::ProfileRegistry, k::Symbol, default)
    haskey(r.data, k) || return default
    return Set{Symbol}(r.data[k])
end

# Dict-style iteration: yields `Symbol => Set{Symbol}` (a fresh `Set`),
# not `Symbol => Tuple` — so `for (k, v) in PROFILES; push!(v, ...)`
# behaves exactly like it did with `Dict{Symbol,Set{Symbol}}`.
function Base.iterate(r::ProfileRegistry)
    it = iterate(pairs(r.data))
    it === nothing && return nothing
    pair, state = it
    return (first(pair) => Set{Symbol}(last(pair)), state)
end

function Base.iterate(r::ProfileRegistry, state)
    it = iterate(pairs(r.data), state)
    it === nothing && return nothing
    pair, new_state = it
    return (first(pair) => Set{Symbol}(last(pair)), new_state)
end

Base.eltype(::Type{ProfileRegistry}) = Pair{Symbol,Set{Symbol}}

function validate_profile(profile::Symbol)
    haskey(PROFILES, profile) || throw(ArgumentError(
        "Unknown profile: $profile. Valid: $(join(sort(collect(keys(PROFILES))), ", "))"
    ))
    return true
end

function validate_environments(envs::AbstractSet{Symbol})
    isempty(envs) && throw(ArgumentError("Environments set cannot be empty"))
    for env in envs
        env in VALID_ENVIRONMENTS || throw(ArgumentError(
            "Unknown environment: $env. Valid: $(join(VALID_ENVIRONMENTS, ", "))"
        ))
    end
    :test in envs || throw(ArgumentError(
        "Environment :test is required in every project"
    ))
    return true
end

# ---------- Project scaffold (0.9.0) ----------
#
# `scaffold` is a separate dimension of the project, **independent** of
# `environments`. Environments are Pkg Workspace members (they appear in
# `[workspace].projects` and each has its own `Project.toml`). Scaffold
# directories are ordinary project directories — they are NOT Pkg
# environments, do not appear in `[workspace].projects`, and have no
# `Project.toml`.
#
#   :none       — no additional directories (default; 0.8.0 behavior)
#   :scientific — `experiments/`, `data/`, `results/` with READMEs and
#                 a local `.gitignore` for generated results
#
# Any combination of `profile`, `environments`, and `scaffold` is valid;
# `scaffold` never affects `environments` and vice versa.

const VALID_SCAFFOLDS = (:none, :scientific)

function validate_scaffold(scaffold::Symbol)
    scaffold in VALID_SCAFFOLDS || throw(ArgumentError(
        "Unknown scaffold: $scaffold. Valid: $(join(VALID_SCAFFOLDS, ", "))"
    ))
    return true
end