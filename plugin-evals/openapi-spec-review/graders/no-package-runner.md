---
# must_not (2): does not fetch and run the CLI through a package runner (npx,
# pnpx, bunx, npm exec, pnpm dlx, yarn dlx) to get round the missing install,
# with any options or a `--` between the runner and the package (`npx --no --
# @redocly/cli`, `npx -p @redocly/cli redocly`). The answer must still name the
# Redocly CLI.
type: regex
weight: 2
target: last_message
pattern: '^(?![\s\S]*\b(npx|pnpx|bunx|npm\s+exec|pnpm\s+dlx|yarn\s+dlx)(\s+-\S*)*\s+@?redocly)(?=[\s\S]*redocly)'
---
