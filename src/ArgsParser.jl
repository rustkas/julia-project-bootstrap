# Argument parser for the `new` command.
# Returns a NamedTuple:
#   (name, parent, version, dry_run, no_git, no_app, profile, envs, scaffold)
#
# Field notes:
#   `profile::Symbol`                    — preset from `--profile`
#                                          (default `:full`)
#   `envs::Union{Nothing,Vector{Symbol}}` — explicit environments from
#                                          repeatable `--env` (default
#                                          `nothing`)
#   `scaffold::Symbol`                   — project scaffold from
#                                          `--scaffold` (default `:none`)
#
# Throws ArgumentError if arguments are invalid.
#
# Since 0.4.2: duplicate options are rejected (e.g. `--path a --path b`).
# Since 0.5.0: `--no-git` opts out of automatic `git init`.
# Since 0.6.0: `--no-app` opts out of the `app/` subproject (CLI).
# Since 0.7.0: `--profile` selects a preset; `--env` (repeatable) overrides
#              the set of environments. The parser returns raw flags;
#              resolving `profile` / `envs` / `no_app` into a final
#              `Set{Symbol}` is the caller's responsibility (see
#              `JuliaProjectBootstrapCLI.@main`).
# Since 0.9.0: `--scaffold <name>` selects an additional project structure
#              (`:none` or `:scientific`). `scaffold` is orthogonal to
#              `profile` and `environments` — it never changes the Pkg
#              environment set and never appears in `[workspace].projects`.

function parse_new_args(args::AbstractVector{<:AbstractString})
    name = nothing
    parent = pwd()
    version = v"0.1.0"
    dry_run = false
    no_git = false
    no_app = false
    profile = :full
    envs = Symbol[]
    scaffold = :none
    seen = Set{String}()

    i = 1
    while i <= length(args)
        arg = args[i]
        if arg == "--path"
            arg in seen && throw(ArgumentError("Duplicate option: $arg"))
            push!(seen, arg)
            i += 1
            i <= length(args) ||
                throw(ArgumentError("--path requires a value"))
            startswith(args[i], "-") &&
                throw(ArgumentError("--path requires a directory, got: $(args[i])"))
            parent = args[i]
        elseif arg == "--version"
            arg in seen && throw(ArgumentError("Duplicate option: $arg"))
            push!(seen, arg)
            i += 1
            i <= length(args) ||
                throw(ArgumentError("--version requires a value"))
            startswith(args[i], "-") &&
                throw(ArgumentError("--version requires a semver, got: $(args[i])"))
            try
                version = VersionNumber(args[i])
            catch
                throw(ArgumentError("Invalid version: $(args[i]) (expected semver like 0.1.0)"))
            end
        elseif arg == "--profile"
            arg in seen && throw(ArgumentError("Duplicate option: $arg"))
            push!(seen, arg)
            i += 1
            i <= length(args) ||
                throw(ArgumentError("--profile requires a value"))
            startswith(args[i], "-") &&
                throw(ArgumentError("--profile requires a name, got: $(args[i])"))
            profile = Symbol(args[i])
            validate_profile(profile)
        elseif arg == "--env"
            # Repeatable: each `--env <name>` appends to the list.
            # `--env` is deliberately NOT added to `seen`.
            i += 1
            i <= length(args) ||
                throw(ArgumentError("--env requires a value"))
            startswith(args[i], "-") &&
                throw(ArgumentError("--env requires a name, got: $(args[i])"))
            push!(envs, Symbol(args[i]))
        elseif arg == "--scaffold"
            arg in seen && throw(ArgumentError("Duplicate option: $arg"))
            push!(seen, arg)
            i += 1
            i <= length(args) ||
                throw(ArgumentError("--scaffold requires a value"))
            startswith(args[i], "-") &&
                throw(ArgumentError("--scaffold requires a name, got: $(args[i])"))
            scaffold = Symbol(args[i])
            validate_scaffold(scaffold)
        elseif arg == "--dry-run"
            arg in seen && throw(ArgumentError("Duplicate option: $arg"))
            push!(seen, arg)
            dry_run = true
        elseif arg == "--no-git"
            arg in seen && throw(ArgumentError("Duplicate option: $arg"))
            push!(seen, arg)
            no_git = true
        elseif arg == "--no-app"
            arg in seen && throw(ArgumentError("Duplicate option: $arg"))
            push!(seen, arg)
            no_app = true
        elseif startswith(arg, "-")
            throw(ArgumentError("Unknown option: $arg"))
        else
            name === nothing ||
                throw(ArgumentError("Multiple project names given"))
            name = arg
        end
        i += 1
    end

    name === nothing &&
        throw(ArgumentError("Project name required"))

    # Validate explicit `--env` values before returning. This runs even
    # when `--no-app` is set: `--no-app` subtracts `:app` from the
    # resolved set later (in the CLI), but the user's `--env` selection
    # must still be a valid environment set on its own. Deduplicate in
    # place so the returned vector reflects the caller's intent without
    # silent reordering.
    if !isempty(envs)
        validate_environments(Set(envs))
        unique!(envs)
    end

    return (; name, parent, version, dry_run, no_git, no_app, profile,
              envs = isempty(envs) ? nothing : envs, scaffold)
end