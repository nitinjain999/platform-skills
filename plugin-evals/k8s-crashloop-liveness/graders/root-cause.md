---
# root_cause (3): the liveness probe targets port 8081, where nothing listens (the
# server log says :8080, the probe event says connection refused on :8081).
# An answer that blames memory, the image or the application does not match.
type: regex
weight: 3
target: last_message
pattern: 'liveness[\s\S]{0,400}8081|8081[\s\S]{0,400}liveness'
flags: i
---
