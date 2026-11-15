function create_project(spec::ProjectSpec)
    validate_destination(spec.destination)
    destination = spec.destination
    mkdir(destination)
    try
        src_dir   = joinpath(destination, "src")
        test_dir  = joinpath(destination, "test")
        bin_dir   = joinpath(destination, "bin")
        docs_dir  = joinpath(destination, "docs")
        docs_src  = joinpath(docs_dir, "src")
        bench_dir = joinpath(destination, "benchmarks")

        mkpath(src_dir); mkpath(test_dir); mkpath(bin_dir)
        mkpath(docs_src); mkpath(bench_dir)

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

        write(joinpath(bench_dir, "Project.toml"),      benchmarks_project_toml(spec))
        write(joinpath(bench_dir, "runbenchmarks.jl"),  benchmarks_run_template(spec))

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
        "benchmarks/Project.toml",
        "benchmarks/runbenchmarks.jl",
    ]
    for f in required
        isfile(joinpath(destination, f)) || error("Missing expected file: $f")
    end

    # 2. Root Project.toml consistency with ProjectSpec
    project = TOML.parsefile(joinpath(destination, "Project.toml"))
    project["name"]    == spec.name            || error("Name mismatch: $(project["name"]) ≠ $(spec.name)")
    project["uuid"]    == string(spec.uuid)    || error("UUID mismatch")
    project["version"] == string(spec.version) || error("Version mismatch")

    # 3. Root dependency isolation: auxiliary tools must not leak into the package
    root_deps = get(project, "deps", Dict{String,Any}())
    for forbidden in ("Test", "Documenter", "BenchmarkTools")
        haskey(root_deps, forbidden) &&
            error("$forbidden must not be a root dependency")
    end

    # 4. Workspace structure and membership
    haskey(project, "workspace") || error("Missing [workspace] section")
    workspace = project["workspace"]
    workspace isa AbstractDict ||
        error("[workspace] must be a table, got $(typeof(workspace))")
    haskey(workspace, "projects") ||
        error("[workspace] section missing \"projects\" key")
    ws = workspace["projects"]
    (ws isa AbstractVector && all(x -> x isa AbstractString, ws)) ||
        error("[workspace].projects must be an array of strings, got $(typeof(ws))")
    "test" in ws       || error("[workspace] must include \"test\"")
    "docs" in ws       || error("[workspace] must include \"docs\"")
    "benchmarks" in ws || error("[workspace] must include \"benchmarks\"")

    # 5. No legacy sections
    haskey(project, "extras")  && error("Legacy section [extras] found")
    haskey(project, "targets") && error("Legacy section [targets] found")

    # 6. test/Project.toml: [deps] and [sources] with path = ".."
    test_project = TOML.parsefile(joinpath(destination, "test", "Project.toml"))
    test_deps = verify_deps_table(test_project, "test/Project.toml")
    haskey(test_deps, spec.name) ||
        error("test/Project.toml missing $(spec.name)")
    haskey(test_deps, "Test") ||
        error("test/Project.toml missing Test")
    test_deps[spec.name] == string(spec.uuid) ||
        error("test/Project.toml has wrong UUID for $(spec.name)")
    test_deps["Test"] == TEST_UUID ||
        error("test/Project.toml has wrong UUID for Test")
    verify_source_entry(test_project, "test/Project.toml", spec.name)

    # 7. docs/Project.toml: Documenter + parent package via [sources]
    docs_project = TOML.parsefile(joinpath(destination, "docs", "Project.toml"))
    docs_deps = verify_deps_table(docs_project, "docs/Project.toml")
    haskey(docs_deps, "Documenter") ||
        error("docs/Project.toml missing Documenter")
    haskey(docs_deps, spec.name) ||
        error("docs/Project.toml missing $(spec.name)")
    docs_deps["Documenter"] == DOCUMENTER_UUID ||
        error("docs/Project.toml has wrong UUID for Documenter")
    docs_deps[spec.name] == string(spec.uuid) ||
        error("docs/Project.toml has wrong UUID for $(spec.name)")
    verify_source_entry(docs_project, "docs/Project.toml", spec.name)

    # 8. benchmarks/Project.toml: BenchmarkTools + parent package via [sources]
    bench_project = TOML.parsefile(joinpath(destination, "benchmarks", "Project.toml"))
    bench_deps = verify_deps_table(bench_project, "benchmarks/Project.toml")
    haskey(bench_deps, "BenchmarkTools") ||
        error("benchmarks/Project.toml missing BenchmarkTools")
    haskey(bench_deps, spec.name) ||
        error("benchmarks/Project.toml missing $(spec.name)")
    bench_deps["BenchmarkTools"] == BENCHMARKTOOLS_UUID ||
        error("benchmarks/Project.toml has wrong UUID for BenchmarkTools")
    bench_deps[spec.name] == string(spec.uuid) ||
        error("benchmarks/Project.toml has wrong UUID for $(spec.name)")
    verify_source_entry(bench_project, "benchmarks/Project.toml", spec.name)

    # 9. CLI executable bit
    cli = joinpath(destination, "bin", lowercase(spec.name))
    (filemode(cli) & 0o111) != 0 || error("CLI is not executable")

    return true
end