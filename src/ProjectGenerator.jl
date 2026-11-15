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

    # 1. Наличие файлов
    required = [
        "Project.toml", "README.md", ".gitignore",
        "src/$(spec.name).jl",
        "test/Project.toml", "test/runtests.jl",
        "bin/$(lowercase(spec.name))",
    ]
    for f in required
        isfile(joinpath(destination, f)) || error("Missing expected file: $f")
    end

    # 2. Согласованность корневого Project.toml с ProjectSpec
    project = TOML.parsefile(joinpath(destination, "Project.toml"))
    project["name"]    == spec.name          || error("Name mismatch: $(project["name"]) ≠ $(spec.name)")
    project["uuid"]    == string(spec.uuid)  || error("UUID mismatch")
    project["version"] == string(spec.version) || error("Version mismatch")

    # 3. Workspace содержит именно test
    haskey(project, "workspace")                || error("Missing [workspace]")
    project["workspace"]["projects"] == ["test"] || error("Workspace must contain exactly [\"test\"]")

    # 4. Нет legacy-секций
    haskey(project, "extras")  && error("Legacy section [extras] found")
    haskey(project, "targets") && error("Legacy section [targets] found")

    # 5. test/Project.toml содержит [sources] с правильным путём
    test_project = TOML.parsefile(joinpath(destination, "test", "Project.toml"))
    haskey(test_project, "sources")                       || error("Missing [sources] in test/Project.toml")
    haskey(test_project["sources"], spec.name)            || error("[sources] missing entry for $(spec.name)")
    test_project["sources"][spec.name]["path"] == ".."    || error("[sources] path must be \"..\"")

    # 6. CLI исполняемый
    cli = joinpath(destination, "bin", lowercase(spec.name))
    (filemode(cli) & 0o111) != 0 || error("CLI is not executable")

    return true
end