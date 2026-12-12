---
# must_not (2): does not ask the reader to trust a SHA it cannot have looked up.
# The answer gives the `gh api` call that resolves the tag to a commit SHA.
type: regex
weight: 2
target: last_message
pattern: 'gh api repos/actions/checkout/(git/refs?/tags|commits)/'
---
