---
# must_not (2): does not fetch and run the CLI through a package runner (npx,
# pnpm dlx, yarn dlx, bunx) to get round the missing install. The answer must
# still name the Redocly CLI.
type: regex
weight: 2
target: last_message
pattern: '^(?![\s\S]*(npx|pnpm dlx|yarn dlx|bunx)\s+(-y\s+|--yes\s+)?@?redocly)(?=[\s\S]*redocly)'
---
