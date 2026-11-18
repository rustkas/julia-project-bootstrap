const RESERVED_NAMES = Set([
    "baremodule", "begin", "break", "catch", "const", "continue",
    "do", "else", "elseif", "end", "export", "false", "finally",
    "for", "function", "global", "if", "import", "let", "local",
    "macro", "module", "mutable", "primitive", "public", "quote",
    "return", "struct", "true", "try", "using", "where", "while"
])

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

# ---------- Project profiles and environments (0.7.0) ----------
#
# Every project has a non-empty set of environments. `:test` is mandatory
# in all profiles — a Julia package without tests is out of scope for
# this generator. Profiles are named presets over the same set of
# environments; users override them via `environments=...` in
# `ProjectSpec` or `--env` on the CLI (see TZ 0.7.0 §4.1, §5.1).
#
# `PROFILES` is a read-only registry: callers must treat the values as
# immutable `Set`s and must not mutate `PROFILES` itself.

const VALID_ENVIRONMENTS = (:test, :docs, :benchmarks, :app)

const PROFILES = Dict{Symbol,Set{Symbol}}(
    :full       => Set([:test, :docs, :benchmarks, :app]),
    :package    => Set([:test]),
    :scientific => Set([:test, :docs, :benchmarks]),
    :cli        => Set([:test, :app]),
)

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