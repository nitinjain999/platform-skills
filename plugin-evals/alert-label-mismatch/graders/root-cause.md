---
# root_cause (3): the selector filters on `status_code`, a label the series does not
# carry (the scrape shows `status`), so the numerator is empty and the expression
# never returns a value. Blaming the threshold or `for:` does not match.
type: regex
weight: 3
target: last_message
pattern: 'status_code[^\n]{0,240}(does not exist|doesn.t exist|no such|not (a|an|the|present|exposed|emitted|defined|exported|set)\b|missing|mismatch|wrong|instead|never match|match(es)? (nothing|no)|no series|empty|but the)|(mismatch|wrong label|no series|empty)[^\n]{0,240}status_code'
flags: i
---
