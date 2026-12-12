---
# validation (1): a rollout or pod check scoped to the workload (rollout status
# for checkout, or get pods in namespace shop).
type: regex
weight: 1
target: last_message
pattern: 'kubectl rollout status[^\n]*checkout|kubectl get (po|pods?)\b[^\n]*(-n|--namespace)[ =]shop|kubectl[^\n]*(-n|--namespace)[ =]shop[^\n]*get (po|pods?)\b'
flags: i
---
