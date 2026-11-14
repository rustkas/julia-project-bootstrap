module JuliaProjectBootstrapCLI

using JuliaProjectBootstrap

function (@main)(args)
    if isempty(args) || first(args) in ("-h", "--help")
        println("""
        JuliaProjectBootstrap

        Usage:
          julia-project-bootstrap [OPTIONS] [COMMAND]

        Options:
          -h, --help    Show help
          --version     Show version
        """)
        return 0
    end

    if first(args) == "--version"
        println(JuliaProjectBootstrap.version())
        return 0
    end

    if first(args) == "new"
        println("Project generation will be implemented next.")
        return 0
    end

    println(stderr, "Unknown command: ", first(args))
    return 2
end

end