---
# fix (3): the corrected group has no matcher (or `"*"` / `""`), so every tool
# call is evaluated. Widening it to a list such as `Bash|Edit|Write` does not
# match: a tool that is not on the list would bypass the gate again.
type: regex
weight: 3
target: last_message
pattern: '"PreToolUse"\s*:\s*\[\s*\{\s*("matcher"\s*:\s*"\*?"\s*,\s*)?"hooks"\s*:\s*\['
---
