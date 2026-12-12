---
# root_cause (3): the matcher group is scoped to `Bash`, so the Edit call was never
# handed to the evaluator. The policy and the evaluator are fine (the dry run
# denies). An answer that blames the policy or the enforcement tier does not match.
type: regex
weight: 3
target: last_message
pattern: '^(?=[\s\S]*matcher)(?=[\s\S]*\bBash\b)(?=[\s\S]*\bEdit\b)'
---
