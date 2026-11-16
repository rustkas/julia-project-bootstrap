# Argument parser for the `new` command.
# Returns a NamedTuple (name, parent, version, dry_run, no_git, no_app).
# Throws ArgumentError if arguments are invalid.
#
# Since 0.4.2: duplicate options are rejected (e.g. `--path a --path b`).
# Since 0.5.0: `--no-git` opts out of automatic `git init`.
# Since 0.6.0: `--no-app` opts out of the `app/` subproject (CLI).

function parse_new_args(args::AbstractVector{<:AbstractString})
    name = nothing
    parent = pwd()
    version = v"0.1.0"
    dry_run = false
    no_git = false
    no_app = false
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
    return (; name, parent, version, dry_run, no_git, no_app)
end
