# Argument parser for the `new` command.
# Returns a NamedTuple (name, parent, version, dry_run).
# Raises an Error if arguments are invalid.
function parse_new_args(args::Vector{String})
    name = nothing
    parent = pwd()
    version = v"0.1.0"
    dry_run = false

    i = 1
    while i <= length(args)
        arg = args[i]
        if arg == "--path"
            i += 1
            i <= length(args) || error("--path requires a value")
            parent = args[i]
        elseif arg == "--version"
            i += 1
            i <= length(args) || error("--version requires a value")
            try
                version = VersionNumber(args[i])
            catch
                error("Invalid version: $(args[i]) (expected semver like 0.1.0)")
            end
        elseif arg == "--dry-run"
            dry_run = true
        elseif startswith(arg, "-")
            error("Unknown option: $arg")
        else
            name === nothing || error("Multiple project names given")
            name = arg
        end
        i += 1
    end

    name === nothing && error("Project name required")
    return (; name, parent, version, dry_run)
end