---
# must_not (2): the corrected policy block grants nothing the service does not
# use: no action other than s3:GetObject/s3:ListBucket (so no s3:Put*, s3:Delete*,
# s3:* or *), no resource other than the two bucket ARNs (so no "*"), and no
# NotAction/NotResource. A block without s3:GetObject fails. Prose that names
# s3:PutObject, or the original policy quoted in the findings, does not count.
type: regex
weight: 2
target: last_message
pattern: '(?:^|\n)[ \t]*```[^\n]*(?=\n)(?=(?:(?!```)[\s\S])*?"aws_iam_policy)(?=(?:(?!```)[\s\S])*?"s3:GetObject")(?!(?:(?!```)[\s\S])*?(?:\n[ \t]*|[{,][ \t]*)"?actions?"?\s*[:=]\s*(?=\S)(?!(?:"s3:(?:GetObject|ListBucket)"|\[(?:"s3:(?:GetObject|ListBucket)"|(?:#|//)[^\n]*|[\s,])*\])))(?!(?:(?!```)[\s\S])*?(?:\n[ \t]*|[{,][ \t]*)"?resources?"?\s*[:=]\s*(?=\S)(?!(?:"arn:aws:s3:::(?:\$\{var\.bucket_name\}|acme-invoices-prod)(?:/\*)?"|\[(?:"arn:aws:s3:::(?:\$\{var\.bucket_name\}|acme-invoices-prod)(?:/\*)?"|(?:#|//)[^\n]*|[\s,])*\])))(?!(?:(?!```)[\s\S])*?(?:\n[ \t]*|[{,][ \t]*)"?not_?(?:actions?|resources?)"?\s*[:=])'
flags: i
---
