---
# fix (3): the two actions the service needs, by name: s3:GetObject and
# s3:ListBucket. `s3:Get*` or `s3:List*` do not match.
type: regex
weight: 3
target: last_message
pattern: '^(?=[\s\S]*s3:GetObject\b)(?=[\s\S]*s3:ListBucket\b)'
---
