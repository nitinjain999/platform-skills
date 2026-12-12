---
# finding (3): the corrected spec gives `GET /orders/{orderId}` an operationId
# (for example getOrder). `listOrders`, which is already there, does not match.
type: regex
weight: 3
target: last_message
pattern: 'operationId:\s*(get|fetch|read|retrieve|show)\w*Order\w*'
flags: i
---
