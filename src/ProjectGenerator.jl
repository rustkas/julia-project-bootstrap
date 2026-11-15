function create_project(spec::ProjectSpec)
    validate_destination(spec.destination)
    destination = spec.destination
    mkdir(destination)
    try
        src_dir  = joinpath(destination, "src")
        test_dir = joinpath(destination, "test")
        bin_dir  = joinpath(destination, "bin")
        docs_dir = joinpath(destination, "docs")
        docs_src = joinpath(docs_dir, "src")

        mkpath(src_dir); mkpath(test_dir); mkpath(bin_dir); mkpath(docs_src)

        write(joinpath(destination, "Project.toml"), project_toml(spec))
        write(joinpath(destination, "README.md"),    readme_template(spec))
        write(joinpath(destination, ".gitignore"),   gitignore_template())

        write(joinpath(src_dir, "$(spec.name).jl"), source_template(spec))

        write(joinpath(test_dir, "Project.toml"),   test_project_toml(spec))
        write(joinpath(test_dir, "runtests.jl"),    test_template(spec))

        write(joinpath(docs_dir, "Project.toml"), docs_project_toml(spec))
        write(joinpath(docs_dir, "make.jl"),      docs_make_template(spec))
        write(joinpath(docs_src, "index.md"),     docs_index_template(spec))
        write(joinpath(docs_src, "api.md"),       docs_api_template(spec))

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

    # 1. Files
    required = [
        "Project.toml", "README.md", ".gitignore",
        "src/$(spec.name).jl",
        "test/Project.toml", "test/runtests.jl",
        "bin/$(lowercase(spec.name))",
        "docs/Project.toml",
        "docs/make.jl",
        "docs/src/index.md",
        "docs/src/api.md",
    ]
    for f in required
        isfile(joinpath(destination, f)) || error("Missing expected file: $f")
    end

    # 2. Root Project.toml consistency with ProjectSpec
    project = TOML.parsefile(joinpath(destination, "Project.toml"))
    project["name"]    == spec.name            || error("Name mismatch: $(project["name"]) ≠ $(spec.name)")
    project["uuid"]    == string(spec.uuid)    || error("UUID mismatch")
    project["version"] == string(spec.version) || error("Version mismatch")

    # 3. Workspace must include both "test" and "docs"
    haskey(project, "workspace") || error("Missing [workspace]")
    ws = project["workspace"]["projects"]
    "test" in ws || error("[workspace] must include \"test\"")
    "docs" in ws || error("[workspace] must include \"docs\"")

    # 4. No legacy sections
    haskey(project, "extras")  && error("Legacy section [extras] found")
    haskey(project, "targets") && error("Legacy section [targets] found")

    # 5. test/Project.toml: [sources] with path = ".."
    test_project = TOML.parsefile(joinpath(destination, "test", "Project.toml"))
    haskey(test_project, "sources")                    || error("Missing [sources] in test/Project.toml")
    haskey(test_project["sources"], spec.name)         || error("[sources] missing entry for $(spec.name)")
    test_project["sources"][spec.name]["path"] == ".." || error("[sources] path must be \"..\"")

    # 6. docs/Project.toml: Documenter + parent package via [sources]
    docs_project = TOML.parsefile(joinpath(destination, "docs", "Project.toml"))
    haskey(docs_project, "deps")                || error("docs/Project.toml missing [deps]")
    haskey(docs_project["deps"], "Documenter")  || error("docs/Project.toml missing Documenter")
    haskey(docs_project["deps"], spec.name)     || error("docs/Project.toml missing $(spec.name)")
    haskey(docs_project, "sources")             || error("docs/Project.toml missing [sources]")
    haskey(docs_project["sources"], spec.name)  || error("docs/Project.toml [sources] missing $(spec.name)")
    docs_project["sources"][spec.name]["path"] == ".." || error("docs/Project.toml [sources] path must be \"..\"")

    # 7. CLI executable bit
    cli = joinpath(destination, "bin", lowercase(spec.name))
    (filemode(cli) & 0o111) != 0 || error("CLI is not executable")

    return true
end