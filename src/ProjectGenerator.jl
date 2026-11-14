function create_project(spec::ProjectSpec)
    validate_destination(spec.destination)
    destination = spec.destination
    mkdir(destination)
    try
        src_dir  = joinpath(destination, "src")
        test_dir = joinpath(destination, "test")
        bin_dir  = joinpath(destination, "bin")
        mkpath(src_dir); mkpath(test_dir); mkpath(bin_dir)

        write(joinpath(destination, "Project.toml"), project_toml(spec))
        write(joinpath(destination, "README.md"),    readme_template(spec))
        write(joinpath(destination, ".gitignore"),   gitignore_template())

        write(joinpath(src_dir, "$(spec.name).jl"), source_template(spec))

        write(joinpath(test_dir, "Project.toml"),   test_project_toml(spec))
        write(joinpath(test_dir, "runtests.jl"),    test_template(spec))

        cli_path = joinpath(bin_dir, lowercase(spec.name))
        write(cli_path, bin_template(spec))
        chmod(cli_path, 0o755)
        verify_project(spec)
    catch
        rm(destination; recursive=true, force=true)
        rethrow()
    end
    return destination
end

function verify_project(spec::ProjectSpec)
    destination = spec.destination
    required = [
        "Project.toml", "README.md", ".gitignore",
        "src/$(spec.name).jl",
        "test/Project.toml", "test/runtests.jl",
        "bin/$(lowercase(spec.name))"
    ]
    for f in required
        isfile(joinpath(destination, f)) ||
            error("Missing expected file: $f")
    end

    project = TOML.parsefile(joinpath(destination, "Project.toml"))
    haskey(project, "extras")  && error("Legacy section [extras] found")
    haskey(project, "targets") && error("Legacy section [targets] found")
    haskey(project, "workspace") ||
        error("Missing [workspace] section")

    return true
end