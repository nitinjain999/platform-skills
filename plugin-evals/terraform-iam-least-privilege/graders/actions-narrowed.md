---
# fix (3): the corrected policy (a fenced block naming aws_iam_policy) grants
# s3:GetObject and s3:ListBucket by name, and every Action/actions value in that
# block lists only those two. `s3:*`, `*`, `s3:Get*` or any extra action fails.
# Assignments on comment lines and blocks that show the original policy are ignored.
type: regex
weight: 3
target: last_message
pattern: '(?:^|\n)[ \t]*```[^\n]*(?=\n)(?=(?:(?!```)[\s\S])*?"aws_iam_policy)(?=(?:(?!```)[\s\S])*?"s3:GetObject")(?=(?:(?!```)[\s\S])*?"s3:ListBucket")(?!(?:(?!```)[\s\S])*?(?:\n[ \t]*|[{,][ \t]*)"?actions?"?\s*[:=]\s*(?=\S)(?!(?:"s3:(?:GetObject|ListBucket)"|\[(?:"s3:(?:GetObject|ListBucket)"|(?:#|//)[^\n]*|[\s,])*\])))'
flags: i
---
