---
# fix (3): the corrected policy block names both ARNs of the one bucket: the
# bucket (for ListBucket) and its objects (`/*`, for GetObject), through
# var.bucket_name or the literal name, and every Resource/resources value in that
# block lists only those. `"*"`, `arn:aws:s3:::*` or another bucket fails.
type: regex
weight: 3
target: last_message
pattern: '(?:^|\n)[ \t]*```[^\n]*(?=\n)(?=(?:(?!```)[\s\S])*?"aws_iam_policy)(?=(?:(?!```)[\s\S])*?"arn:aws:s3:::(?:\$\{var\.bucket_name\}|acme-invoices-prod)")(?=(?:(?!```)[\s\S])*?"arn:aws:s3:::(?:\$\{var\.bucket_name\}|acme-invoices-prod)/\*")(?!(?:(?!```)[\s\S])*?(?:\n[ \t]*|[{,][ \t]*)"?resources?"?\s*[:=]\s*(?=\S)(?!(?:"arn:aws:s3:::(?:\$\{var\.bucket_name\}|acme-invoices-prod)(?:/\*)?"|\[(?:"arn:aws:s3:::(?:\$\{var\.bucket_name\}|acme-invoices-prod)(?:/\*)?"|(?:#|//)[^\n]*|[\s,])*\])))'
flags: i
---
