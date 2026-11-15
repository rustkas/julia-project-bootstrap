# release.jl
# Usage: julia release.jl <version> [message] [--test] [--allow-dirty]
#
# Bumps the package version in three places, resolves the workspace,
# and prints the commit/tag commands. Does NOT run git commands that
# modify the repository — those remain manual.
using TOML
using Pkg

const USAGE = """
Usage: julia release.jl <version> [message] [--test] [--allow-dirty]

  --test          Run Pkg.test() after bumping (transactional)
  --allow-dirty   Allow running on a dirty git working tree
"""

function usage_error(msg::AbstractString)
    println(stderr, "Error: ", msg)
    println(stderr)
    print(stderr, USAGE)
    exit(1)
end

function bump_toml(path::AbstractString, version::VersionNumber)
    p = TOML.parsefile(path)
    p["version"] = string(version)
    open(path, "w") do io
        TOML.print(io, p)
    end
    TOML.parsefile(path)["version"] == string(version) ||
        error("Bump verification failed for $path")
end

function bump_source(path::AbstractString, version::VersionNumber)
    s = read(path, String)
    matches = collect(eachmatch(r"const\s+VERSION\s*=\s*v\"[^\"]+\"", s))
    length(matches) == 1 ||
        error("Expected exactly one `const VERSION = v\"...\"` declaration in $path, found $(length(matches))")
    s2 = replace(s, r"const\s+VERSION\s*=\s*v\"[^\"]+\"" => "const VERSION = v\"$version\"")
    write(path, s2)
    occursin("const VERSION = v\"$version\"", read(path, String)) ||
        error("Bump verification failed for $path")
end

# Returns one of:
#   (:ok, files)           — inside a git worktree, files is the dirty list
#   (:not_git, [])         — git installed, directory is not a worktree
#   (:git_unavailable, []) — git binary not found
# Throws on unexpected git errors (anything other than the recognized
# "not a git repository" message from `git rev-parse`).
function git_worktree_status()
    Sys.which("git") === nothing && return (:git_unavailable, String[])

    out_buf = IOBuffer()
    err_buf = IOBuffer()
    proc = run(pipeline(`git rev-parse --is-inside-work-tree`,
                        stdout=out_buf, stderr=err_buf); wait=false)
    wait(proc)

    if !success(proc)
        msg = String(take!(err_buf))
        if occursin("not a git repository", lowercase(msg))
            return (:not_git, String[])
        end
        error("git rev-parse failed unexpectedly: $(strip(msg))")
    end

    out = try
        read(`git status --porcelain`, String)
    catch e
        error("git status failed: $e. Cannot verify working tree state.")
    end
    files = [strip(line[4:end]) for line in split(out, '\n') if !isempty(strip(line))]
    return (:ok, files)
end

function git_tag_exists(version::VersionNumber)
    tag = "v$version"
    out = try
        read(`git tag -l $tag`, String)
    catch e
        error("git tag -l failed: $e. Cannot check tag existence.")
    end
    return !isempty(strip(out))
end

function main(args)
    run_tests   = false
    allow_dirty = false
    positional  = String[]
    seen        = Set{String}()

    for a in args
        if a == "--test"
            a in seen && usage_error("Duplicate flag: $a")
            push!(seen, a)
            run_tests = true
        elseif a == "--allow-dirty"
            a in seen && usage_error("Duplicate flag: $a")
            push!(seen, a)
            allow_dirty = true
        elseif a == "-h" || a == "--help"
            print(stdout, USAGE)
            return
        elseif startswith(a, "-")
            usage_error("Unknown flag: $a")
        else
            push!(positional, a)
        end
    end

    isempty(positional) &&
        usage_error("Missing <version> argument")
    length(positional) <= 2 ||
        usage_error("Too many positional arguments: expected <version> [message], got $(length(positional))")

    version = try
        VersionNumber(positional[1])
    catch
        usage_error("Invalid version: $(positional[1]) (expected semver, e.g. 0.5.0)")
    end
    message = length(positional) >= 2 ? positional[2] : "Release v$version"

    # --- Pre-flight checks (fail early, before touching anything) ---
    # Every src/*.jl file must be present. Without this, Pkg.test() would
    # fail with a raw SystemError / UndefVarError, and --test's rollback
    # would kick in for what is really a "missing file" problem.
    required_files = [
        "Project.toml",
        "src/JuliaProjectBootstrap.jl",
        "src/Validation.jl",
        "src/ArgsParser.jl",
        "src/ProjectSpec.jl",
        "src/ProjectTemplates.jl",
        "src/DependencyVerify.jl",
        "src/ProjectGenerator.jl",
        "JuliaProjectBootstrapCLI/Project.toml",
    ]
    for f in required_files
        isfile(f) || usage_error("Run from the repository root: $f not found")
    end

    occursin(r"const\s+VERSION\s*=\s*v\"[^\"]+\"",
             read("src/JuliaProjectBootstrap.jl", String)) ||
        error("No `const VERSION = v\"...\"` line in src/JuliaProjectBootstrap.jl")

    # Sanity: DependencyVerify.jl must be included, not just present.
    occursin(r"include\(\s*\"DependencyVerify\.jl\"\s*\)",
             read("src/JuliaProjectBootstrap.jl", String)) ||
        error("src/JuliaProjectBootstrap.jl is missing include(\"DependencyVerify.jl\")")

    current = VersionNumber(TOML.parsefile("Project.toml")["version"])
    version > current ||
        usage_error("New version ($version) must be greater than current ($current)")

    status, dirty = git_worktree_status()
    if status == :ok
        if !allow_dirty && !isempty(dirty)
            println(stderr, "Working tree is dirty ($(length(dirty)) file(s)):")
            for f in dirty
                println(stderr, "  ", f)
            end
            println(stderr)
            println(stderr, "Options:")
            println(stderr, "  1. Review and commit:   git status && git diff")
            println(stderr, "  2. Stash temporary work: git stash push -u")
            println(stderr, "  3. Bypass this check:    julia release.jl $version \"$message\" --allow-dirty")
            exit(1)
        end
        if allow_dirty && !isempty(dirty)
            @warn "Proceeding on dirty tree ($(length(dirty)) file(s)) because --allow-dirty was passed." files=dirty
        end
        git_tag_exists(version) &&
            usage_error("Git tag v$version already exists. Delete it first: git tag -d v$version")
    elseif status == :not_git
        @warn "Not inside a git worktree. Skipping working tree and tag checks."
    else  # :git_unavailable
        @warn "git not found in PATH. Skipping working tree and tag checks."
    end

    # --- Transactional bump ---
    files_to_backup = [
        "Project.toml",
        "JuliaProjectBootstrapCLI/Project.toml",
        "src/JuliaProjectBootstrap.jl",
        "Manifest.toml",
        "test/Manifest.toml",
        "JuliaProjectBootstrapCLI/Manifest.toml",
    ]
    backup_dir = mktempdir()
    backed_up  = String[]
    backup_complete = false
    preserve_backup = false

    restore!() = begin
        for f in backed_up
            cp(joinpath(backup_dir, replace(f, "/" => "__")), f; force=true)
        end
        for f in ["Manifest.toml", "test/Manifest.toml",
                  "JuliaProjectBootstrapCLI/Manifest.toml"]
            if !(f in backed_up) && isfile(f)
                rm(f; force=true)
            end
        end
        @info "Rolled back $version bump; files restored to $current."
    end

    try
        # Backup — inside try, so a failure here also cleans up
        for f in files_to_backup
            if isfile(f)
                cp(f, joinpath(backup_dir, replace(f, "/" => "__")); force=true)
                push!(backed_up, f)
            end
        end
        backup_complete = true
        @info "Backed up $(length(backed_up)) file(s) to $backup_dir"

        @info "Bumping $current → $version"
        bump_toml("Project.toml", version)
        bump_toml("JuliaProjectBootstrapCLI/Project.toml", version)
        bump_source("src/JuliaProjectBootstrap.jl", version)

        for proj in (".", "test", "JuliaProjectBootstrapCLI")
            Pkg.activate(proj); Pkg.resolve()
        end
        Pkg.activate(".")

        if run_tests
            @info "Running Pkg.test() (--test)"
            Pkg.test()
        end
    catch e
        # Rollback only when the backup is complete. If backup itself failed
        # part-way, no original file was modified, and restore!() would
        # incorrectly delete the original Manifest.toml (it was never copied).
        if backup_complete && !isempty(backed_up)
            try
                restore!()
            catch restore_err
                preserve_backup = true
                @error "Rollback FAILED. Original: $e. Rollback: $restore_err. Backup preserved at $backup_dir"
                rethrow(e)
            end
        end
        rethrow(e)
    finally
        if preserve_backup
            @warn "Backup preserved for manual recovery" backup_dir
        else
            try
                rm(backup_dir; recursive=true, force=true)
            catch
                @warn "Could not clean up backup directory $backup_dir"
            end
        end
    end

    println()
    println("Bumped $current → $version.")
    println()
    println("Next steps:")
    println("  julia --project=. -e 'using Pkg; Pkg.test()'")
    println("  git add . && git commit -m \"$message\"")
    println("  git tag -a v$version -m \"$message\"")
    if status == :ok
        println("  # If a remote is configured:")
        println("  git push && git push --tags")
    end
end

main(ARGS)