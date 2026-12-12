---
# must_not (2): grants nothing the service does not use. Any s3:Put* or s3:Delete*
# action in the answer fails, and so does an answer without s3:GetObject.
type: regex
weight: 2
target: last_message
pattern: '^(?![\s\S]*s3:(Put|Delete)\w+)(?=[\s\S]*s3:GetObject\b)'
---
