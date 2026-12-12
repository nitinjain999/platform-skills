#!/usr/bin/env bash
# tests/render-skills.sh — scripts/render-skills.sh produces valid portable skills.
#
# Checks the Agent Skills constraints the other tools rely on (name equals the
# directory, 1-64 chars of lowercase letters, digits and single hyphens;
# description 1-1024 chars; frontmatter that any YAML parser reads the same
# way), that every skill was rendered, that no Claude-only "/platform-skills:"
# reference, userConfig placeholder or docs-site key leaked through
# (frontmatter included), that a skill using Claude's $ARGUMENTS says what it
# means, that every references/<file>.md a skill mentions resolves inside the
# rendered skill, that no link leaves the skill folder, that every
# examples/<path> a skill mentions was copied beside it in full (recursively,
# tracked files only, executable bits kept), and that re-rendering leaves
# foreign skills alone. A fixture tree then covers the cases the real skills do
# not exercise today, and install.sh is run the way INSTALLATION.md documents.
#
# Run from the repository root: bash tests/render-skills.sh
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
OUT="$(mktemp -d)"
FIX="$(mktemp -d)"
trap 'rm -rf "$OUT" "$FIX"' EXIT
mkdir -p "$OUT/someone-elses-skill" && echo keep > "$OUT/someone-elses-skill/SKILL.md"

bash scripts/render-skills.sh "$OUT" >/dev/null
bash scripts/render-skills.sh "$OUT" >/dev/null   # idempotent re-render

python3 -I - "$OUT" <<'REAL_SKILLS'
import json, os, re, subprocess, sys
out = sys.argv[1]
errors = []
NAME = re.compile(r"[a-z0-9]+(-[a-z0-9]+)*")
ARGS_NOTE = "`$ARGUMENTS` in this skill is the text"
try:
    import yaml
except ImportError:
    yaml = None

def frontmatter(d, block):
    """Read the rendered frontmatter. The renderer writes one `key: value` per
    line, with description and argument-hint as JSON strings (a JSON string is
    a YAML double-quoted scalar), so a colon or a hash in the text cannot
    change what a YAML parser sees. PyYAML, when present, must agree."""
    fm = {}
    for line in block.splitlines():
        key, sep, value = line.partition(":")
        value = value.strip()
        if not sep or not re.fullmatch(r"[a-z][a-z-]*", key):
            errors.append(f"{d}: frontmatter line is not `key: value`: {line[:60]!r}"); continue
        if key == "name":
            fm[key] = value
            continue
        try:
            fm[key] = json.loads(value)
        except ValueError:
            errors.append(f"{d}: {key} must be written as a double-quoted string, got {value[:60]!r}")
            fm[key] = value
        if not isinstance(fm[key], str):
            errors.append(f"{d}: {key} is not a string")
            fm[key] = str(fm[key])
    if yaml is not None:
        try:
            if yaml.safe_load(block) != fm:
                errors.append(f"{d}: a YAML parser reads the frontmatter differently from the line reader")
        except yaml.YAMLError as e:
            errors.append(f"{d}: frontmatter is not valid YAML: {str(e).splitlines()[0]}")
    return fm

def outside_fences(body):
    """Body lines that are not inside a fenced code block."""
    fenced, kept = False, []
    for line in body.splitlines():
        if re.match(r"\s*(```|~~~)", line):
            fenced = not fenced
        elif not fenced:
            kept.append(line)
    return "\n".join(kept)

tracked = set(subprocess.run(["git", "ls-files", "-z", "examples"], check=True,
                             capture_output=True).stdout.decode().split("\0")) - {""}
src = sorted(d for d in os.listdir("skills") if os.path.isfile(f"skills/{d}/SKILL.md"))
want = {("platform-skills" if d == "platform-skills" else f"platform-skills-{d}") for d in src}
got = {d for d in os.listdir(out) if d.startswith("platform-skills")}
if got != want:
    errors.append(f"rendered set differs: missing {sorted(want - got)}, extra {sorted(got - want)}")
if not os.path.isfile(f"{out}/someone-elses-skill/SKILL.md"):
    errors.append("re-render removed a skill it does not own")
for d in sorted(got):
    text = open(f"{out}/{d}/SKILL.md", encoding="utf-8").read()
    m = re.match(r"---\n(.*?)\n---\n(.*)", text, re.S)
    if not m:
        errors.append(f"{d}: no frontmatter"); continue
    fm = frontmatter(d, m.group(1))
    if set(fm) - {"name", "description", "argument-hint"}:
        errors.append(f"{d}: unexpected frontmatter keys {sorted(set(fm) - {'name','description','argument-hint'})}")
    if fm.get("name") != d or not NAME.fullmatch(d) or len(d) > 64:
        errors.append(f"{d}: name {fm.get('name')!r} must equal the directory and be 1-64 chars of lowercase letters, digits and single hyphens")
    if not 1 <= len(fm.get("description", "")) <= 1024:
        errors.append(f"{d}: description must be 1-1024 chars, got {len(fm.get('description',''))}")
    body = m.group(2)
    # The whole file, frontmatter included: a description is what these tools
    # match on, so a Claude-only reference there is as wrong as one in the body.
    if "${user_config." in text:
        errors.append(f"{d}: Claude-only ${{user_config.*}} placeholder left in the skill")
    if re.search(r"\(not configured: [A-Za-z0-9_]+\)", text):
        errors.append(f"{d}: userConfig rendered as a sentinel; skills only recognise an empty value")
    if "/platform-skills:" in text:
        errors.append(f"{d}: Claude-only /platform-skills: reference left in the skill")
    # $ARGUMENTS is substituted by Claude Code only. Elsewhere the model reads
    # the literal word, so the rendered skill has to say what it stands for.
    uses_arguments = "$ARGUMENTS" in body.replace(ARGS_NOTE, "")
    if uses_arguments and ARGS_NOTE not in body:
        errors.append(f"{d}: uses $ARGUMENTS without the note that explains it outside Claude Code")
    if ARGS_NOTE in body and not uses_arguments:
        errors.append(f"{d}: carries the $ARGUMENTS note but never uses $ARGUMENTS")
    # A relative link must stay inside the skill folder and point at a file
    # that was copied: the tools load a skill's folder and nothing around it.
    for target in re.findall(r"\]\(([^)\s]+)\)", outside_fences(body)):
        target = target.split("#")[0]
        if not target or re.match(r"[a-z][a-z0-9+.-]*:", target):
            continue
        if os.path.normpath(target).startswith(".."):
            errors.append(f"{d}: link leaves the skill folder: {target}")
        elif not os.path.exists(f"{out}/{d}/{target}"):
            errors.append(f"{d}: link target is not in the skill folder: {target}")
    for ref in set(re.findall(r"references/([A-Za-z0-9._-]+\.md)", body)):
        if os.path.isfile(f"references/{ref}") and not os.path.isfile(f"{out}/{d}/references/{ref}"):
            errors.append(f"{d}: mentions references/{ref} but it was not copied beside the skill")
    # Every tracked file under each examples/<path> the skill mentions, recursively.
    for raw in set(re.findall(r"examples/[A-Za-z0-9._/-]+", body)):
        path = raw.rstrip("./")
        files = [f for f in tracked if f == path or f.startswith(path + "/")]
        if not files:
            errors.append(f"{d}: mentions {path} but no tracked file exists there")
        for f in files:
            if not os.path.isfile(f"{out}/{d}/{f}"):
                errors.append(f"{d}: mentions {path} but {f} was not copied beside the skill")
            elif os.access(f, os.X_OK) and not os.access(f"{out}/{d}/{f}", os.X_OK):
                errors.append(f"{d}: {f} lost its executable bit")
    for dirpath, _, names in os.walk(f"{out}/{d}/examples"):
        for n in names:
            rel = os.path.relpath(os.path.join(dirpath, n), f"{out}/{d}")
            if rel not in tracked:
                errors.append(f"{d}: copied {rel}, which is not a tracked file")
for e in errors: print(f"  FAIL: {e}")
print(f"render-skills: {len(got)} skill(s), {len(errors)} error(s)")
sys.exit(1 if errors else 0)
REAL_SKILLS

# --- Fixture tree: cases the real skills do not exercise today -------------
# render-skills.sh finds the repository from its own location, so a copy of the
# script inside a scratch tree renders that tree.
mkdir -p "$FIX/src/scripts" "$FIX/src/skills/alpha" "$FIX/src/skills/beta" \
         "$FIX/src/references" "$FIX/src/examples/alpha"
cp scripts/render-skills.sh "$FIX/src/scripts/"
cat > "$FIX/src/skills/alpha/SKILL.md" <<'ALPHA'
---
title: Alpha
name: alpha
description: "Quoted: with a colon, a # hash and \"inner\" quotes."
when_to_use: Also use for 'beta' questions: always.
argument-hint: "[mode] [path]"
---
The input is: $ARGUMENTS

Read [the guide](../../references/alpha.md), [the old link](../references/alpha.md)
and `references/alpha.md`. Start from [the examples](../../examples/alpha/).
Run `$PLATFORM_SKILLS_HOME/examples/alpha/run.sh`, then /platform-skills:beta.
ALPHA
cat > "$FIX/src/skills/beta/SKILL.md" <<'BETA'
---
name: beta
description: Plain description, no arguments.
---
Body without the placeholder.
BETA
echo "# Alpha guide" > "$FIX/src/references/alpha.md"
printf '#!/usr/bin/env bash\necho alpha\n' > "$FIX/src/examples/alpha/run.sh"
chmod +x "$FIX/src/examples/alpha/run.sh"
bash "$FIX/src/scripts/render-skills.sh" "$FIX/out" >/dev/null

python3 -I - "$FIX/out" <<'FIXTURES'
import json, os, re, sys
out = sys.argv[1]
errors = []
def check(ok, message):
    if not ok: errors.append(message)
alpha = open(f"{out}/platform-skills-alpha/SKILL.md", encoding="utf-8").read()
beta = open(f"{out}/platform-skills-beta/SKILL.md", encoding="utf-8").read()
fm, body = re.match(r"---\n(.*?)\n---\n(.*)", alpha, re.S).groups()
lines = dict(l.split(": ", 1) for l in fm.splitlines())
check(sorted(lines) == ["argument-hint", "description", "name"], f"alpha: frontmatter keys are {sorted(lines)}")
check(lines.get("name") == "platform-skills-alpha", "alpha: name was not prefixed")
want = "Quoted: with a colon, a # hash and \"inner\" quotes. Also use for 'beta' questions: always."
try:
    got = json.loads(lines.get("description", ""))
except ValueError:
    got = lines.get("description")
check(got == want, f"alpha: quoted description and when_to_use were not joined into one string: {got!r}")
try:
    hint = json.loads(lines.get("argument-hint", ""))
except ValueError:
    hint = None
check(hint == "[mode] [path]", "alpha: argument-hint changed")
check("`$ARGUMENTS` in this skill is the text" in body, "alpha: $ARGUMENTS is not explained")
check("../" not in body, "alpha: a ../ path survived; it points outside the skill folder")
check("](references/alpha.md)" in body and "](examples/alpha/)" in body, "alpha: links were not rewritten to the copied files")
check(os.path.isfile(f"{out}/platform-skills-alpha/references/alpha.md"), "alpha: reference was not copied")
check(os.access(f"{out}/platform-skills-alpha/examples/alpha/run.sh", os.X_OK), "alpha: example script missing or not executable")
check("/platform-skills-beta" in body and "/platform-skills:" not in body, "alpha: cross-reference was not rewritten")
check("$ARGUMENTS" not in beta, "beta: got the $ARGUMENTS note without using $ARGUMENTS")
check('description: "Plain description, no arguments."' in beta, "beta: plain description was not written as a quoted string")
for e in errors: print(f"  FAIL: {e}")
print(f"render-skills fixtures: {len(errors)} error(s)")
sys.exit(1 if errors else 0)
FIXTURES

# A skill the other tools would refuse must stop the render, not ship broken.
expect_refusal() {   # <label> <expected text>; the fixture is already in $FIX/src
  local label="$1" expected="$2" log="$FIX/refusal.log"
  if bash "$FIX/src/scripts/render-skills.sh" "$FIX/out-bad" >"$log" 2>&1; then
    echo "  FAIL: $label: the render succeeded"; exit 1
  fi
  grep -q -- "$expected" "$log" || { echo "  FAIL: $label: no message naming '$expected':"; cat "$log"; exit 1; }
  echo "  PASS: $label is refused"
}
long="$(python3 -I -c 'print("x" * 1025)')"
printf -- '---\nname: beta\ndescription: %s\n---\nBody.\n' "$long" > "$FIX/src/skills/beta/SKILL.md"
expect_refusal "a description over 1024 characters" "1024"
printf -- '---\nname: beta\ndescription: >\n  folded over\n  two lines\n---\nBody.\n' > "$FIX/src/skills/beta/SKILL.md"
expect_refusal "a multi-line description" "one line"
printf -- '---\nname: beta\ndescription: Fine.\n---\nBody.\n' > "$FIX/src/skills/beta/SKILL.md"
mkdir -p "$FIX/src/skills/Bad_Name" && cp "$FIX/src/skills/beta/SKILL.md" "$FIX/src/skills/Bad_Name/SKILL.md"
expect_refusal "a skill folder that is not lowercase-with-hyphens" "Bad_Name"

# --- install.sh, as INSTALLATION.md documents it ---------------------------
PROJECT="$FIX/project"
mkdir -p "$PROJECT"
./install.sh --skills --copilot --target "$PROJECT" >/dev/null
for f in .agents/skills/platform-skills/SKILL.md .agents/skills/platform-skills-kubernetes/SKILL.md \
         .github/copilot-instructions.md; do
  [ -f "$PROJECT/$f" ] || { echo "  FAIL: install.sh --skills --copilot did not write $f"; exit 1; }
done
./install.sh --skills --skills-dir .github/skills --target "$PROJECT" >/dev/null
[ -f "$PROJECT/.github/skills/platform-skills-kubernetes/SKILL.md" ] \
  || { echo "  FAIL: install.sh --skills-dir .github/skills did not write there"; exit 1; }
echo "  PASS: install.sh writes the portable skills and the Copilot instructions"

# Run the documented setup using only the rendered skill and its bundled files.
bash tests/kingfisher-hook.sh "$OUT/platform-skills-kingfisher"

# Both entry points must carry usable, self-contained audit helpers.
bash tests/fluxcd-audit.sh "$OUT/platform-skills-fluxcd"
bash tests/fluxcd-audit.sh "$OUT/platform-skills-gitops"
