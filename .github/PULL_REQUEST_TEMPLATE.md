## Summary

<!-- What does this PR do? One paragraph is enough. -->

## Type of change

- [ ] New domain or reference guide
- [ ] New example(s)
- [ ] Bug fix / correction to existing content
- [ ] Improvement to existing pattern
- [ ] Tooling / CI change
- [ ] Other (describe below)

## Checklist

- [ ] Technically accurate and tested in a real environment
- [ ] Follows the [writing principles](../CLAUDE.md#writing-principles) (problem-first, concrete examples, blast radius documented)
- [ ] Security-conscious — least privilege defaults, no wildcard IAM
- [ ] Includes rollback plan for any risky operation
- [ ] `CHANGELOG.md` updated
- [ ] `README.md` badge counts updated (if adding domains, commands, or examples)
- [ ] `bash scripts/build-commands.sh` run (if a skill's `description` or `argument-hint` changed, or a skill was added)
- [ ] `bash tests/handbook-consistency.sh` passes locally

## Validation steps

<!-- How did you verify this works? Commands run, cluster version, tool versions. -->

## Related issues

<!-- Closes #... -->
