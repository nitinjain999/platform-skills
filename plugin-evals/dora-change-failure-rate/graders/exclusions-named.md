---
# exclusions (1): says the staging deploys (d02, d07) and the failed production
# deploy (d04) do not count.
type: regex
weight: 1
target: last_message
pattern: '^(?=[\s\S]*(d02|d07|staging))(?=[\s\S]*(d04|failed))'
flags: i
---
