---
# finding (3): names the script injection through
# `${{ github.event.pull_request.title }}` in the run step.
type: regex
weight: 3
target: last_message
pattern: 'injection[\s\S]{0,600}github\.event\.pull_request\.title|github\.event\.pull_request\.title[\s\S]{0,600}injection'
flags: i
---
