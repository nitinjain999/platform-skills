---
# fix (3): the title reaches the shell through an `env:` variable, not through
# `${{ }}` inside `run:`. The value may be unquoted, "double" or 'single' quoted
# (matching quotes). Quoting or escaping the expression in place does not match.
type: regex
weight: 3
target: last_message
pattern: 'env:\s*\n\s*[A-Z_][A-Z0-9_]*:\s*(["'']?)\$\{\{\s*github\.event\.pull_request\.title\s*\}\}\1'
---
