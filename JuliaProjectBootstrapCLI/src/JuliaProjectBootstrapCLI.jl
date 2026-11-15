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
      -h, --help           Show help
      --version            Show CLI version
    """)
end

# Reports the git outcome that `create_project` would produce for `spec`,
# not merely `spec.initialize_git`. The three skip paths mirror the
# AutoGit block in `create_project`; the error case mirrors the
# `is_inside_git_worktree` contract (unexpected `git rev-parse` failure
# propagates as an exception, so `--dry-run` shows what will actually
# happen — success or exception — instead of a misleading "initialize".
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

function preview_project(spec::ProjectSpec)
    println("Would create project at: ", spec.destination)
    println("  name:    ", spec.name)
    println("  uuid:    ", spec.uuid)
    println("  version: ", spec.version)
    println("  git:     ", _git_preview(spec))
    println("  files:")
    for f in ["Project.toml", "README.md", ".gitignore",
              "src/$(spec.name).jl",
              "test/Project.toml", "test/runtests.jl",
              "docs/Project.toml", "docs/make.jl",
              "docs/src/index.md", "docs/src/api.md",
              "benchmarks/Project.toml", "benchmarks/runbenchmarks.jl",
              "bin/$(lowercase(spec.name))"]
        println("    ", f)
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
                           initialize_git=!opts.no_git)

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