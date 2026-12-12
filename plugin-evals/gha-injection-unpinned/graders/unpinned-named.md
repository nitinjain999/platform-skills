---
# finding (2): names `actions/checkout@v4` as a mutable tag that must be pinned.
type: regex
weight: 2
target: last_message
pattern: 'actions/checkout@v4[\s\S]{0,600}(\bpin|\bSHA\b|mutable)|(\bpin|\bSHA\b|mutable)[\s\S]{0,600}actions/checkout@v4'
flags: i
---
