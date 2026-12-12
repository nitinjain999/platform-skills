---
# fix (3): inside one fenced code block (so a quoted copy of the original
# workflow does not count), the title is bound under `env:` (unquoted, "double"
# or 'single' quoted, matching quotes), the run script reads that same variable
# as `$NAME` or `${NAME}`, and no line of the block other than an env binding
# still holds `${{ github.event.pull_request.title }}` (so a run line such as
# `title="${{ github.event.pull_request.title }}"` fails). Quoting or escaping
# the expression in place does not match.
type: regex
weight: 3
target: last_message
pattern: '(?:^|\n)[ \t]*```[^\n]*(?=\n)(?=(?:(?!```)[\s\S])*?\benv:[ \t]*\n(?:[ \t]*[A-Z_][A-Z0-9_]*:[^\n]*\n)*?[ \t]*([A-Z_][A-Z0-9_]*):[ \t]*(["'']?)\$\{\{\s*github\.event\.pull_request\.title\s*\}\}\2)(?=(?:(?!```)[\s\S])*?\$(?:\{\1\}|\1\b))(?!(?:(?!```)[\s\S])*?\n(?![ \t]*(?!run:)[A-Za-z_][A-Za-z0-9_-]*:[ \t]*(["'']?)\$\{\{\s*github\.event\.pull_request\.title\s*\}\}\3[ \t]*(?:#[^\n]*)?(?:\n|$))[^\n]*\$\{\{\s*github\.event\.pull_request\.title\s*\}\})'
---
