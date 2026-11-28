# Returns true if `dir` is inside a git worktree (an existing repo or
# one of its sub-directories). Returns false if git is not installed,
# `dir` is not inside any worktree, or `git rev-parse` reports the
# recognized "not a git repository" message. Any **other** non-zero
# exit from `git rev-parse` (corrupted `.git/`, permissions, unexpected
# git configuration) raises an exception with the captured `stderr`,
# matching the classification used by `release.jl`.
#
# If `dir` does not exist yet (e.g. it is `spec.destination` before
# `create_project` has run `mkdir`), the probe falls back to `dirname(dir)`.
# Inside `create_project` this branch is never taken — the destination is
# created by `mkdir` before the AutoGit block runs — but the fallback
# keeps the helper useful for callers that inspect a not-yet-created path.
function is_inside_git_worktree(dir::AbstractString)
    Sys.which("git") === nothing && return false
    probe = isdir(dir) ? dir : dirname(dir)

    out_buf = IOBuffer()
    err_buf = IOBuffer()
    proc = run(pipeline(`git -C $probe rev-parse --is-inside-work-tree`,
        stdout=out_buf, stderr=err_buf); wait=false)
    wait(proc)

    if !success(proc)
        msg = String(take!(err_buf))
        if occursin("not a git repository", lowercase(msg))
            return false
        end
        error("git rev-parse failed unexpectedly in $probe: $(strip(msg))")
    end
    return true
end


# Create the project described by `spec`.
#
# Every directory and file gated by an environment is written only if
# `spec.environments` contains that environment. Base files (root
# `Project.toml`, `README.md`, `.gitignore`, `src/`, `bin/`,
# `.github/workflows/ci.yml`) are always written.
#
# Since 0.9.0: when `spec.scaffold === :scientific`, additional plain
# project directories `experiments/`, `data/`, `results/` are written.
# These are NOT Pkg environments — they have no `Project.toml` and do
# NOT appear in `[workspace].projects`. `scaffold` is independent from
# `environments`: any combination is valid.
function create_project(spec::ProjectSpec)
    validate_name(spec.name)
    validate_profile(spec.profile)
    validate_scaffold(spec.scaffold)
    validate_environments(spec.environments)
    validate_destination(spec.destination)
    destination = spec.destination
    envs = spec.environments
    mkdir(destination)
    try
        src_dir = joinpath(destination, "src")
        bin_dir = joinpath(destination, "bin")
        gh_dir = joinpath(destination, ".github", "workflows")

        mkpath(src_dir)
        mkpath(bin_dir)
        mkpath(gh_dir)

        # --- Always-present base files ---
        write(joinpath(destination, "Project.toml"), project_toml(spec))
        write(joinpath(destination, "README.md"), readme_template(spec))
        write(joinpath(destination, ".gitignore"), gitignore_template())

        write(joinpath(src_dir, "$(spec.name).jl"), source_template(spec))

        write(joinpath(gh_dir, "ci.yml"), ci_workflow_template(spec))

        cli_path = joinpath(bin_dir, lowercase(spec.name))
        write(cli_path, bin_template(spec))
        chmod(cli_path, 0o755)

        # --- :test (required in every profile, but gated for symmetry) ---
        if :test in envs
            test_dir = joinpath(destination, "test")
            mkpath(test_dir)
            write(joinpath(test_dir, "Project.toml"), test_project_toml(spec))
            write(joinpath(test_dir, "runtests.jl"), test_template(spec))
        end

        # --- :docs ---
        if :docs in envs
            docs_dir = joinpath(destination, "docs")
            docs_src = joinpath(docs_dir, "src")
            mkpath(docs_src)
            write(joinpath(docs_dir, "Project.toml"), docs_project_toml(spec))
            write(joinpath(docs_dir, "make.jl"), docs_make_template(spec))
            write(joinpath(docs_src, "index.md"), docs_index_template(spec))
            write(joinpath(docs_src, "api.md"), docs_api_template(spec))
        end

        # --- :benchmarks ---
        if :benchmarks in envs
            bench_dir = joinpath(destination, "benchmarks")
            mkpath(bench_dir)
            write(joinpath(bench_dir, "Project.toml"), benchmarks_project_toml(spec))
            write(joinpath(bench_dir, "runbenchmarks.jl"), benchmarks_run_template(spec))
        end

        # --- :app ---
        if :app in envs
            app_dir = joinpath(destination, "app")
            app_src = joinpath(app_dir, "src")
            mkpath(app_src)
            write(joinpath(app_dir, "Project.toml"), app_project_toml(spec))
            write(joinpath(app_src, "$(spec.name)CLI.jl"), app_source_template(spec))
        end

        # --- scaffold: experiments/, data/, results/ (0.9.0) ---
        # Plain project directories, not Pkg environments. Written only
        # when `spec.scaffold === :scientific`. `scaffold` is independent
        # of `environments` — no `Project.toml`, no `[workspace].projects`
        # entry for these directories.
        if spec.scaffold === :scientific
            experiments_dir = joinpath(destination, "experiments")
            data_dir = joinpath(destination, "data")
            results_dir = joinpath(destination, "results")
            mkpath(experiments_dir)
            mkpath(data_dir)
            mkpath(results_dir)
            write(joinpath(experiments_dir, "README.md"), experiments_readme_template())
            write(joinpath(data_dir, "README.md"), data_readme_template())
            write(joinpath(results_dir, "README.md"), results_readme_template())
            write(joinpath(results_dir, ".gitignore"), results_gitignore_template())
        end

        # AutoGit: initialize a git repository unless explicitly disabled
        # or the destination is already inside an existing worktree (to
        # avoid accidentally nesting a `.git/` in a parent repo).
        if spec.initialize_git
            if Sys.which("git") === nothing
                @warn "git not found in PATH; skipping git init" destination=spec.destination
            elseif is_inside_git_worktree(spec.destination)
                @info "Destination is inside an existing git worktree; skipping git init" destination=spec.destination
            else
                # Use Cmd([...]) to pass `destination` as a single argument
                # without interpolation. Cmd-literal `$spec.destination` is
                # parsed as `$(spec).destination` and produces a garbage
                # directory name built from string(spec); the array form is
                # immune to that and also handles paths with spaces / `$`.
                run(Cmd(["git", "init", "-q", spec.destination]))
                @info "Initialized git repository" destination=spec.destination
            end
        end

        verify_project(spec)
    catch
        try
            rm(destination; recursive=true, force=true)
        catch cleanup_err
            @error "Failed to clean up generated project" cleanup_err destination=destination
        end
        rethrow()
    end
    return destination
end


# Check an existing project against `spec`. Every check that involves an
# environment-gated artefact runs only when `spec.environments` contains
# that environment; when the environment is absent the corresponding
# directory must **not** exist. Base checks (root `Project.toml`,
# `[workspace]`, root-dep isolation, CLI bit) always run.
#
# Since 0.7.0 (audit 4.4, 4.5):
#   * root `Project.toml` is validated with explicit `haskey` + type
#     checks for `name`/`uuid`/`version` — a corrupted file yields
#     "Project.toml: missing required key \"uuid\"" instead of a raw
#     `KeyError`;
#   * `[workspace].projects` is validated for duplicates, absolute paths
#     and `..` components, not only for missing/extra required entries.
#
# Since 0.7.1: `[workspace].projects` is also validated for exact
# membership and canonical order against `spec.environments`.
#
# Since 0.9.0: scaffold directories are checked separately from
# environment directories. With `spec.scaffold === :scientific`,
# `experiments/README.md`, `data/README.md`, `results/README.md`, and
# `results/.gitignore` must exist. With `spec.scaffold === :none`,
# `experiments/`, `data/`, and `results/` must NOT exist. Scaffold
# directories are NOT Pkg environments and are not checked against
# `[workspace].projects`.
function verify_project(spec::ProjectSpec)
    validate_name(spec.name)
    validate_profile(spec.profile)
    validate_scaffold(spec.scaffold)
    validate_environments(spec.environments)
    destination = spec.destination
    envs = spec.environments

    # 1. Base files (always required).
    base_required = [
        "Project.toml", "README.md", ".gitignore",
        "src/$(spec.name).jl",
        "bin/$(lowercase(spec.name))",
        ".github/workflows/ci.yml",
    ]
    for f in base_required
        isfile(joinpath(destination, f)) || error("Missing expected file: $f")
    end

    # 2. Environment-gated files (present only if the environment is on).
    if :test in envs
        for f in ["test/Project.toml", "test/runtests.jl"]
            isfile(joinpath(destination, f)) || error("Missing expected file: $f")
        end
    end
    if :docs in envs
        for f in ["docs/Project.toml", "docs/make.jl",
            "docs/src/index.md", "docs/src/api.md"]
            isfile(joinpath(destination, f)) || error("Missing expected file: $f")
        end
    end
    if :benchmarks in envs
        for f in ["benchmarks/Project.toml", "benchmarks/runbenchmarks.jl"]
            isfile(joinpath(destination, f)) || error("Missing expected file: $f")
        end
    end
    if :app in envs
        for f in ["app/Project.toml", "app/src/$(spec.name)CLI.jl"]
            isfile(joinpath(destination, f)) || error("Missing expected file: $f")
        end
    end

    # 3. Absent-environment directories must not exist.
    #    (`:test` is required by `validate_environments`, so the `test/`
    #    absence branch is unreachable via `ProjectSpec`; written for
    #    symmetry with the other environments.)
    if !(:test in envs)
        !isdir(joinpath(destination, "test")) ||
            error("Unexpected test/ directory (test not in environments)")
    end
    if !(:docs in envs)
        !isdir(joinpath(destination, "docs")) ||
            error("Unexpected docs/ directory (docs not in environments)")
    end
    if !(:benchmarks in envs)
        !isdir(joinpath(destination, "benchmarks")) ||
            error("Unexpected benchmarks/ directory (benchmarks not in environments)")
    end
    if !(:app in envs)
        !isdir(joinpath(destination, "app")) ||
            error("Unexpected app/ directory (app not in environments)")
    end

    # 3b. Project scaffold directories (0.9.0).
    #     `scaffold` is a dimension separate from `environments`:
    #     scaffold directories are NOT Pkg environments and are not
    #     listed in `[workspace].projects`.
    if spec.scaffold === :scientific
        for f in ["experiments/README.md", "data/README.md",
            "results/README.md", "results/.gitignore"]
            isfile(joinpath(destination, f)) || error("Missing expected file: $f")
        end
    else  # :none
        for d in ("experiments", "data", "results")
            !isdir(joinpath(destination, d)) ||
                error("Unexpected $d/ directory (scaffold is $(spec.scaffold))")
        end
    end

    # 4. Root Project.toml consistency with ProjectSpec.
    #    Audit 4.4: explicit presence and type checks so that a corrupted
    #    Project.toml produces a clear, actionable error message instead
    #    of an internal `KeyError` / `MethodError`.
    project = TOML.parsefile(joinpath(destination, "Project.toml"))
    project isa AbstractDict ||
        error("Project.toml must be a TOML table, got $(typeof(project))")
    for key in ("name", "uuid", "version")
        haskey(project, key) ||
            error("Project.toml: missing required key \"$key\"")
        project[key] isa AbstractString ||
            error("Project.toml: \"$key\" must be a string, got $(typeof(project[key]))")
    end
    project["name"] == spec.name || error("Name mismatch: $(project["name"]) ≠ $(spec.name)")
    project["uuid"] == string(spec.uuid) || error("UUID mismatch")
    project["version"] == string(spec.version) || error("Version mismatch")

    # 5. Root dependency isolation: auxiliary tools must not leak into the package.
    root_deps = get(project, "deps", Dict{String,Any}())
    root_deps isa AbstractDict ||
        error("Project.toml [deps] must be a table, got $(typeof(root_deps))")
    for forbidden in ("Test", "Documenter", "BenchmarkTools")
        haskey(root_deps, forbidden) &&
            error("$forbidden must not be a root dependency")
    end

    # 6. Workspace structure and membership — one check per environment.
    #    Audit 4.5: additionally reject duplicate entries, absolute paths
    #    and `..` components. Previously only membership (present/absent
    #    per environment) was validated, which accepted e.g.
    #    `["test", "test"]` or `["test", "../evil"]` as syntactically
    #    valid.
    haskey(project, "workspace") || error("Missing [workspace] section")
    workspace = project["workspace"]
    workspace isa AbstractDict ||
        error("[workspace] must be a table, got $(typeof(workspace))")
    haskey(workspace, "projects") ||
        error("[workspace] section missing \"projects\" key")
    ws = workspace["projects"]
    (ws isa AbstractVector && all(x -> x isa AbstractString, ws)) ||
        error("[workspace].projects must be an array of strings, got $(typeof(ws))")
    length(ws) == length(unique(ws)) ||
        error("[workspace].projects contains duplicate entries: $ws")
    for x in ws
        isabspath(x) &&
            error("[workspace].projects entry must be relative, got absolute path: $(repr(x))")
        occursin(r"(^|/)\.\.(/|$)", x) &&
            error("[workspace].projects entry must not contain \"..\": $(repr(x))")
    end
    for env in VALID_ENVIRONMENTS
        name = String(env)
        if env in envs
            name in ws ||
                error("[workspace] must include \"$name\" ($env in environments)")
        else
            !(name in ws) ||
                error("[workspace] must not include \"$name\" ($env not in environments)")
        end
    end
    # Exact workspace membership and canonical order.
    expected_projects = [
        String(env) for env in VALID_ENVIRONMENTS if env in envs
    ]

    if ws != expected_projects
        if sort(ws) == sort(expected_projects)
            error(
                "[workspace].projects order mismatch: " *
                    "expected $(repr(expected_projects)), got $(repr(ws))"
            )
        else
            error(
                "[workspace].projects mismatch: " *
                    "expected $(repr(expected_projects)), got $(repr(ws))"
            )
        end
    end

    # 7. No legacy sections.
    haskey(project, "extras") && error("Legacy section [extras] found")
    haskey(project, "targets") && error("Legacy section [targets] found")

    # 8. test/Project.toml: [deps] and [sources] with path = "..".
    if :test in envs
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
    end

    # 9. docs/Project.toml: Documenter + parent package via [sources].
    if :docs in envs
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
    end

    # 10. benchmarks/Project.toml: BenchmarkTools + parent package via [sources].
    if :benchmarks in envs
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
    end

    # 11. CLI executable bit (Unix only; Windows has no such concept).
    if !Sys.iswindows()
        cli = joinpath(destination, "bin", lowercase(spec.name))
        (filemode(cli) & 0o111) != 0 || error("CLI is not executable")
    end

    # 12. app/ subproject — only if `:app in envs`.
    if :app in envs
        app_dir = joinpath(destination, "app")
        app_project = joinpath(app_dir, "Project.toml")
        app_cli_source = joinpath(app_dir, "src", "$(spec.name)CLI.jl")

        app_proj = TOML.parsefile(app_project)

        # Package metadata: name/uuid/version are required for
        # `julia -m <Name>CLI` and `Pkg.Apps.develop` to load `app/`
        # as a package (not just as an environment).
        expected_cli_name = "$(spec.name)CLI"
        haskey(app_proj, "name") ||
            error("app/Project.toml missing `name`")
        app_proj["name"] == expected_cli_name ||
            error("app/Project.toml name must be \"$expected_cli_name\", got $(repr(app_proj["name"]))")
        haskey(app_proj, "uuid") ||
            error("app/Project.toml missing `uuid`")
        app_proj["uuid"] == string(uuid5(spec.uuid, expected_cli_name)) ||
            error("app/Project.toml uuid mismatch (expected deterministic uuid5 of main uuid + \"$expected_cli_name\")")
        haskey(app_proj, "version") ||
            error("app/Project.toml missing `version`")
        app_proj["version"] == string(spec.version) ||
            error("app/Project.toml version must match main package version")

        # [deps]: parent package with correct UUID.
        app_deps = verify_deps_table(app_proj, "app/Project.toml")
        haskey(app_deps, spec.name) ||
            error("app/Project.toml missing $(spec.name)")
        app_deps[spec.name] == string(spec.uuid) ||
            error("app/Project.toml has wrong UUID for $(spec.name)")

        # [sources]: parent package path = "..".
        verify_source_entry(app_proj, "app/Project.toml", spec.name)

        # [apps]: table containing the executable command name.
        haskey(app_proj, "apps") ||
            error("app/Project.toml missing [apps] section")
        apps = app_proj["apps"]
        apps isa AbstractDict ||
            error("app/Project.toml [apps] must be a table, got $(typeof(apps))")
        cli_name = lowercase(spec.name)
        haskey(apps, cli_name) ||
            error("app/Project.toml [apps] missing entry \"$cli_name\"")
        app_entry = apps[cli_name]
        app_entry isa AbstractDict ||
            error("app/Project.toml [apps].$cli_name must be a table, got $(typeof(app_entry))")
    end

    return true
end