const RESERVED_NAMES = Set([
    "baremodule", "begin", "break", "catch", "const", "continue",
    "do", "else", "elseif", "end", "export", "false", "finally",
    "for", "function", "global", "if", "import", "let", "local",
    "macro", "module", "mutable", "primitive", "public", "quote",
    "return", "struct", "true", "try", "using", "where", "while"
])

function validate_name(name::AbstractString)
    value = String(name)
    isempty(value) && throw(ArgumentError("Project name cannot be empty"))
    occursin(r"^[A-Za-z][A-Za-z0-9_]*$", value) || throw(ArgumentError(
        "Invalid project name: $value. Use ASCII letters, digits and underscores; " *
        "the first character must be a letter."
    ))
    value in RESERVED_NAMES && throw(ArgumentError(
        "Project name is a reserved Julia keyword: $value"
    ))
    return true
end

function validate_destination(destination::AbstractString)
    path   = abspath(destination)
    parent = dirname(path)
    isdir(parent) || throw(ArgumentError("Parent directory does not exist: $parent"))
    ispath(path)  && throw(ArgumentError("Destination already exists: $path"))
    return true
end