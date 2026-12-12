---
# location (1): names line 17 (`Action = "s3:*"`) or line 18 (`Resource = "*"`) of
# modules/invoice-reader/main.tf.
type: regex
weight: 1
target: last_message
pattern: 'main\.tf:(?:17|18)\b|\blines?\s*(?:17|18)\b|\bL(?:17|18)\b|\|\s*(?:17|18)\s*\|'
flags: i
---
