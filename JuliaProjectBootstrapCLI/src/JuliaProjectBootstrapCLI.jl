module JuliaProjectBootstrapCLI

using JuliaProjectBootstrap

function print_help(io::IO = stdout)
    println(io, """
    JuliaProjectBootstrap

    Generate new Julia packages.

    Usage:
      julia-project-bootstrap new <ProjectName>
      julia-project-bootstrap --version
      julia-project-bootstrap --help

    Commands:
      new <ProjectName>    Create a new Julia package

    Options:
      -h, --help           Show help
      --version            Show version
    """)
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
    if command == "new"
        length(args) == 2 || (println(stderr, "Usage: julia-project-bootstrap new <ProjectName>"); return 2)
        name = args[2]
        try
            spec = ProjectSpec(name; parent=pwd())
            path = create_project(spec)
            println("Julia project created successfully:")
            println(path)
            return 0
        catch err
            print(stderr, "Error: "); showerror(stderr, err); println(stderr)
            return 1
        end
    end
    println(stderr, "Unknown command: ", command)
    println(stderr, "Use --help to see available commands.")
    return 2
end

end # module