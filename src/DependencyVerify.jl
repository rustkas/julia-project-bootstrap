function verify_source_entry(project::AbstractDict,
                              file::AbstractString,
                              pkg::AbstractString)
    haskey(project, "sources") ||
        error("$file missing [sources] section")
    sources = project["sources"]
    sources isa AbstractDict ||
        error("$file [sources] must be a table, got $(typeof(sources))")
    haskey(sources, pkg) ||
        error("$file [sources] missing entry for $pkg")
    entry = sources[pkg]
    entry isa AbstractDict ||
        error("$file [sources].$pkg must be a table, got $(typeof(entry))")
    haskey(entry, "path") ||
        error("$file [sources].$pkg missing \"path\" key")
    entry["path"] == ".." ||
        error("$file [sources].$pkg path must be \"..\", got $(repr(entry["path"]))")
    return true
end

function verify_deps_table(project::AbstractDict, file::AbstractString)
    haskey(project, "deps") ||
        error("$file missing [deps] section")
    deps = project["deps"]
    deps isa AbstractDict ||
        error("$file [deps] must be a table, got $(typeof(deps))")
    return deps
end