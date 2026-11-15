# release.jl
# Usage: julia release.jl <version> [message] [--test] [--allow-dirty]
#
# Bumps the package version in three places, resolves the workspace,
# and prints the commit/tag commands. Does NOT run git commands itself.
using TOML
using Pkg

function bump_toml(path::AbstractString, version::VersionNumber)
    p = TOML.parsefile(path)
    p["version"] = string(version)
    open(path, "w") do io
        TOML.print(io, p)
    end
end

function bump_source(path::AbstractString, version::VersionNumber)
    s = read(path, String)
    s2 = replace(s, r"const\s+VERSION\s*=\s*v\"[^\"]+\"" => "const VERSION = v\"$version\"")
    s2 == s && error("No `const VERSION = v\"...\"` line found in $path")
    write(path, s2)
end

function main(args)
    run_tests   = false
    allow_dirty = false
    positional  = String[]
    for a in args
        if a == "--test"
            run_tests = true
        elseif a == "--allow-dirty"
            allow_dirty = true
        elseif startswith(a, "-")
            error("Unknown flag: $a")
        else
            push!(positional, a)
        end
    end

    isempty(positional) &&
        error("Usage: julia release.jl <version> [message] [--test] [--allow-dirty]")

    version = try
        VersionNumber(positional[1])
    catch
        error("Invalid version: $(positional[1]) (expected semver, e.g. 0.3.0)")
    end
    message = length(positional) >= 2 ? positional[2] : "Release v$version"

    # Sanity checks
    for f in ("Project.toml", "src/JuliaProjectBootstrap.jl",
              "JuliaProjectBootstrapCLI/Project.toml")
        isfile(f) || error("Run from the repository root: $f not found")
    end

    current = VersionNumber(TOML.parsefile("Project.toml")["version"])
    version > current ||
        error("New version ($version) must be greater than current ($current)")

    if isdir(".git")
        if !allow_dirty
            status = try
                read(`git status --porcelain`, String)
            catch
                ""
            end
            !isempty(strip(status)) &&
                error("Working tree is dirty. Commit or stash first, or pass --allow-dirty.")
        end
        existing_tag = try
            strip(read(`git tag -l v$version`, String))
        catch
            ""
        end
        !isempty(existing_tag) &&
            error("Git tag v$version already exists. Delete it first: git tag -d v$version")
    end

    # --- Transactional bump ------------------------------------------------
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
    for f in files_to_backup
        if isfile(f)
            cp(f, joinpath(backup_dir, replace(f, "/" => "__")); force=true)
            push!(backed_up, f)
        end
    end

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
        bump_toml("Project.toml", version)
        bump_toml("JuliaProjectBootstrapCLI/Project.toml", version)
        bump_source("src/JuliaProjectBootstrap.jl", version)

        for proj in (".", "test", "JuliaProjectBootstrapCLI")
            Pkg.activate(proj); Pkg.resolve()
        end
        Pkg.activate(".")

        if run_tests
            Pkg.test()
        end
    catch e
        restore!()
        rethrow(e)
    end

    println()
    println("Bumped $current → $version.")
    println()
    println("Next steps:")
    println("  julia --project=. -e 'using Pkg; Pkg.test()'")
    println("  git add . && git commit -m \"$message\"")
    println("  git tag -a v$version -m \"$message\"")
end

main(ARGS)