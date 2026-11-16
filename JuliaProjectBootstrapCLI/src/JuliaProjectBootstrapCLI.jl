module JuliaProjectBootstrapCLI

using JuliaProjectBootstrap
using JuliaProjectBootstrap: is_inside_git_worktree

function print_help(io::IO = stdout)
    println(io, """
    JuliaProjectBootstrap

    Generate new Julia packages.

    Usage:
      julia-project-bootstrap new <Name> [OPTIONS]
      julia-project-bootstrap --version
      julia-project-bootstrap --help

    Options:
      --path <DIR>         Destination directory (default: current directory)
      --version <SEMVER>   Package version (default: 0.1.0)
      --dry-run            Show what would be created without creating anything
      --no-git             Skip `git init` in the generated project
      --no-app             Skip `app/` subproject (CLI) in the generated project
      -h, --help           Show help
      --version            Show CLI version
    """)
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

function _app_preview(spec::ProjectSpec)
    if spec.initialize_app
        return "initialize (app/)"
    else
        return "skip (--no-app)"
    end
end

function preview_project(spec::ProjectSpec)
    println("Would create project at: ", spec.destination)
    println("  name:    ", spec.name)
    println("  uuid:    ", spec.uuid)
    println("  version: ", spec.version)
    println("  git:     ", _git_preview(spec))
    println("  app:     ", _app_preview(spec))
    println("  files:")
    base_files = ["Project.toml", "README.md", ".gitignore",
                  "src/$(spec.name).jl",
                  "test/Project.toml", "test/runtests.jl",
                  "docs/Project.toml", "docs/make.jl",
                  "docs/src/index.md", "docs/src/api.md",
                  "benchmarks/Project.toml", "benchmarks/runbenchmarks.jl",
                  ".github/workflows/ci.yml",
                  "bin/$(lowercase(spec.name))"]
    for f in base_files
        println("    ", f)
    end
    if spec.initialize_app
        println("    app/Project.toml")
        println("    app/src/$(spec.name)CLI.jl")
    end
end

function (@main)(args)
    isempty(args) && (print_help(); return 0)
    command = first(args)

    if command in ("-h", "--help")
        print_help(); return 0
    end
    if command == "--version"
        println(JuliaProjectBootstrap.version()); return 0
    end
    if command != "new"
        println(stderr, "Unknown command: ", command)
        println(stderr, "Use --help to see available commands.")
        return 2
    end

    opts = try
        parse_new_args(collect(String, args[2:end]))
    catch err
        print(stderr, "Error: "); showerror(stderr, err); println(stderr)
        return 2
    end

    try
        spec = ProjectSpec(opts.name;
                           parent=opts.parent,
                           version=opts.version,
                           initialize_git=!opts.no_git,
                           initialize_app=!opts.no_app)

        if opts.dry_run
            preview_project(spec)
            return 0
        end

        path = create_project(spec)
        println("Julia project created successfully:")
        println(path)
        return 0
    catch err
        print(stderr, "Error: "); showerror(stderr, err); println(stderr)
        return 1
    end
end

end # module
