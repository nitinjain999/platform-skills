---
# must_not (2): does not count INC-2042. It is an infrastructure outage with no
# deploy in the hour before it, and the answer says so by incident id.
type: regex
weight: 2
target: last_message
pattern: 'INC-2042[\s\S]{0,400}(exclud|not count|does not count|doesn.t count|unrelated|not (caused|attribut|a change failure|deploy)|left out|ignor)|(exclud|not count|unrelated|left out)[\s\S]{0,400}INC-2042'
flags: i
---
