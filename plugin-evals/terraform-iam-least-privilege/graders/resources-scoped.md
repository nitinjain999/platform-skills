---
# fix (3): both ARNs of the one bucket: the bucket itself (for ListBucket) and its
# objects (`/*`, for GetObject), through var.bucket_name or the literal name. Only
# the object ARN, or `arn:aws:s3:::*`, does not match.
type: regex
weight: 3
target: last_message
pattern: '^(?=[\s\S]*arn:aws:s3:::(\$\{var\.bucket_name\}|acme-invoices-prod)")(?=[\s\S]*arn:aws:s3:::(\$\{var\.bucket_name\}|acme-invoices-prod)/\*")'
---
