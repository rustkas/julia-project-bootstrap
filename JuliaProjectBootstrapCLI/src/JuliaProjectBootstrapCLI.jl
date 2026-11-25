module JuliaProjectBootstrapCLI

using JuliaProjectBootstrap
using JuliaProjectBootstrap: is_inside_git_worktree, VALID_ENVIRONMENTS

function print_help(io::IO=stdout)
    println(
        io,
        """
JuliaProjectBootstrap

Generate new Julia packages.

Usage:
  julia-project-bootstrap new <Name> [OPTIONS]
  julia-project-bootstrap --version
  julia-project-bootstrap --help

Options:
  --path <DIR>         Destination directory (default: current directory)
  --version <SEMVER>   Package version (default: 0.1.0)
  --profile <NAME>     Project profile: full (default), package,
                       scientific, cli
  --env <NAME>         Add an environment to the generated set:
                       test, docs, benchmarks, app. Repeatable.
                       Overrides --profile.
  --scaffold <NAME>    Project scaffold: none (default) or scientific.
                       Scientific scaffold adds experiments/, data/, and
                       results/ — plain project directories, not Pkg
                       environments. Independent of --profile / --env.
  --dry-run            Show what would be created without creating anything
  --no-git             Skip `git init` in the generated project
  --no-app             Skip `app/` subproject (subtract `:app` from the
                       resolved environment set)
  -h, --help           Show help
  --version            Show CLI version
"""
    )
end

function _git_preview(spec::ProjectSpec)
    if !spec.initialize_git
        return "skip (--no-git)"
    end
    if Sys.which("git") === nothing
        return "skip (git not found in PATH)"
    end
    try
        if is_inside_git_worktree(spec.destination)
            return "skip (destination is inside an existing git worktree)"
        else
            return "initialize (.git/)"
        end
    catch err
        return "would fail: " * sprint(showerror, err)
    end
end

# `no_app` is passed by `@main` so we can distinguish the three ways
# `:app` can be absent from `spec.environments`:
#   * `--no-app` was passed            → "skip (--no-app)"
#   * profile excludes `:app`          → "skip (profile=...)"
#   * `--env` selected a set without it → "skip (--env)"
# The `envs:` line printed by `preview_project` remains the authoritative
# source of the actual set.
function _app_preview(spec::ProjectSpec, no_app::Bool)
    if :app in spec.environments
        return "initialize (app/)"
    elseif no_app
        return "skip (--no-app)"
    elseif !(:app in PROFILES[spec.profile])
        return "skip (profile=$(spec.profile))"
    else
        return "skip (--env)"
    end
end

function preview_project(spec::ProjectSpec; no_app::Bool=false)
    envs_str = join(
        [String(e) for e in VALID_ENVIRONMENTS if e in spec.environments],
        ", ",
    )
    println("Would create project at: ", spec.destination)
    println("  name:    ", spec.name)
    println("  uuid:    ", spec.uuid)
    println("  version: ", spec.version)
    println("  profile: ", spec.profile)
    println("  envs:    ", envs_str)
    println("  scaffold: ", spec.scaffold)
    println("  git:     ", _git_preview(spec))
    println("  app:     ", _app_preview(spec, no_app))
    println("  files:")

    base_files = [
        "Project.toml", "README.md", ".gitignore",
        "src/$(spec.name).jl",
        ".github/workflows/ci.yml",
        "bin/$(lowercase(spec.name))",
    ]
    for f in base_files
        println("    ", f)
    end
    if :test in spec.environments
        println("    test/Project.toml")
        println("    test/runtests.jl")
    end
    if :docs in spec.environments
        println("    docs/Project.toml")
        println("    docs/make.jl")
        println("    docs/src/index.md")
        println("    docs/src/api.md")
    end
    if :benchmarks in spec.environments
        println("    benchmarks/Project.toml")
        println("    benchmarks/runbenchmarks.jl")
    end
    if :app in spec.environments
        println("    app/Project.toml")
        println("    app/src/$(spec.name)CLI.jl")
    end
    if spec.scaffold === :scientific
        println("    experiments/README.md")
        println("    data/README.md")
        println("    results/README.md")
        println("    results/.gitignore")
    end
end

function (@main)(args)
    isempty(args) && (print_help(); return 0)
    command = first(args)

    if command in ("-h", "--help")
        print_help()
        return 0
    end
    if command == "--version"
        println(JuliaProjectBootstrap.version())
        return 0
    end
    if command != "new"
        println(stderr, "Unknown command: ", command)
        println(stderr, "Use --help to see available commands.")
        return 2
    end

    opts = try
        parse_new_args(collect(String, args[2:end]))
    catch err
        print(stderr, "Error: ")
        showerror(stderr, err)
        println(stderr)
        return 2
    end

    try
        # Resolve the environment set from `--profile` / `--env` / `--no-app`.
        # `--env` overrides `--profile`; `--no-app` subtracts `:app` from
        # the resolved set. The result is always passed as `environments=`
        # to `ProjectSpec`, so the CLI's resolution is the single source
        # of truth (the spec's `profile` field is diagnostic only).
        envs = opts.envs === nothing ?
               copy(PROFILES[opts.profile]) :
               Set{Symbol}(opts.envs)
        opts.no_app && delete!(envs, :app)

        spec = ProjectSpec(opts.name;
            parent=opts.parent,
            version=opts.version,
            initialize_git=(!opts.no_git),
            profile=opts.profile,
            environments=envs,
            scaffold=opts.scaffold)

        if opts.dry_run
            preview_project(spec; no_app=opts.no_app)
            return 0
        end

        path = create_project(spec)
        println("Julia project created successfully:")
        println(path)
        return 0
    catch err
        print(stderr, "Error: ")
        showerror(stderr, err)
        println(stderr)
        return 1
    end
end

end # module