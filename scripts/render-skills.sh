#!/usr/bin/env bash
# scripts/render-skills.sh — render skills/ as portable Agent Skills for tools
# that are not the Claude plugin. GitHub Copilot (agent mode in VS Code, Copilot
# CLI, the cloud agent), Cursor and Codex all read <dir>/<name>/SKILL.md, for
# example from a project's .agents/skills/ or .github/skills/.
#
# The Claude plugin namespaces its skills (/platform-skills:<name>); these tools
# do not, so a skill named "debug" or "commit" would collide with the user's own.
# Each rendered skill is therefore renamed platform-skills-<name> (the router
# keeps "platform-skills"), and:
#   - frontmatter keeps only name, description (with any when_to_use appended
#     to it) and argument-hint; the docs-site keys (title, sidebar_label,
#     custom_edit_url) are dropped. description and argument-hint are written
#     as double-quoted strings, so a colon or a hash in the text cannot change
#     what a YAML parser reads
#   - a skill these tools would refuse stops the render before anything is
#     written: a name that is not 1-64 lowercase letters, digits and single
#     hyphens, a description that is empty or over 1024 characters, or a kept
#     field written over several lines
#   - "/platform-skills:<name>" cross-references become "/platform-skills-<name>",
#     in the description as well as the body
#   - ${user_config.KEY} placeholders (Claude plugin only) become empty, which
#     is what each skill already treats as "not configured, ask the user"
#   - $ARGUMENTS (substituted by Claude Code only) stays, and a note at the top
#     of the skill says what it stands for
#   - every references/<file>.md a skill mentions is copied into that skill's
#     own references/ directory, and a ../ in front of references/ or examples/
#     is dropped, so the relative path in the text resolves inside the folder
#   - every examples/<path> a skill mentions (a file, or a directory copied
#     recursively) is copied into that skill's own examples/ directory, for the
#     same reason: scripts, manifests and workflows the skill tells the agent
#     to run or start from. Only files tracked by git are copied (local
#     .terraform caches, state and tfvars stay behind); outside a git checkout
#     those are skipped by name instead
#   - each skill's own scripts/ directory is copied beside SKILL.md, with the
#     same tracked-file filtering and executable-bit preservation
#
# Paths that only a copied reference mentions are not followed: the skill
# folder holds what SKILL.md itself names.
#
# Usage: bash scripts/render-skills.sh <destination-skills-dir>
# The destination's existing platform-skills* directories are replaced; any
# other skills in it are left alone.

set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="${1:?usage: render-skills.sh <destination-skills-dir>}"

python3 -I - "$ROOT_DIR" "$DEST" <<'PY'
import fnmatch, json, os, re, shutil, subprocess, sys
root, dest = sys.argv[1], sys.argv[2]
PREFIX = "platform-skills"
KEEP = ("name", "description", "argument-hint")
# Claude-only trigger text, folded into description for the other tools.
FOLDED = "when_to_use"
EXAMPLE_PATH = re.compile(r"examples/[A-Za-z0-9._/-]+")
VALID_NAME = re.compile(r"[a-z0-9]+(-[a-z0-9]+)*")
ARGUMENTS_NOTE = (
    "> `$ARGUMENTS` in this skill is the text the user gave with the request: what follows\n"
    "> the skill name when it is run as a slash command, or the request itself when the\n"
    "> skill was picked automatically. Treat it as empty when they gave none.\n\n"
)

def tracked_files(prefix):
    try:
        out = subprocess.run(["git", "-C", root, "ls-files", "-z", "--", prefix],
                             check=True, capture_output=True).stdout.decode()
        files = [f for f in out.split("\0") if f and os.path.isfile(os.path.join(root, f))]
        return files
    except (OSError, subprocess.CalledProcessError):
        pass
    # Not a git checkout: exclude build caches and local Terraform inputs.
    skip_dirs = {".terraform", ".git", "node_modules", "__pycache__", ".venv"}
    skip_files = (".terraform.lock.hcl", "*.tfstate", "*.tfstate.*", "*.tfvars", "*.tfvars.json", "*.pyc")
    files = []
    for d, dirs, names in os.walk(os.path.join(root, prefix)):
        dirs[:] = [x for x in dirs if x not in skip_dirs]
        files += [os.path.relpath(os.path.join(d, n), root) for n in names
                  if not any(fnmatch.fnmatch(n, p) for p in skip_files)]
    return files

EXAMPLES = sorted(tracked_files("examples"))

def examples_for(body):
    """Tracked files under every examples/<path> the body mentions."""
    picked = set()
    for raw in set(EXAMPLE_PATH.findall(body)):
        path = raw.rstrip("./")
        picked.update(f for f in EXAMPLES if f == path or f.startswith(path + "/"))
    return sorted(picked)

def target_name(name):
    return PREFIX if name == PREFIX else f"{PREFIX}-{name}"

def portable(text):
    # Applied to the whole file, frontmatter included: descriptions name other
    # skills too, and that text is what these tools match on.
    text = re.sub(r"/platform-skills:([a-z0-9-]+)", lambda mm: f"/{target_name(mm.group(1))}", text)
    # userConfig values are substituted by the Claude plugin only. Render them
    # empty: every skill that reads one treats an empty value as not configured.
    return re.sub(r"\$\{user_config\.[A-Za-z0-9_]+\}", "", text)

def frontmatter(source, lines):
    """The single-line `key: value` fields of a frontmatter block, unquoted."""
    fields, key = {}, None
    for line in lines:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if line[0] in " \t-":      # belongs to the key above it
            if key in KEEP or key == FOLDED:
                sys.exit(f"{source}: write {key} on one line; these tools are sent a single-line value")
            continue
        key, _, value = line.partition(":")
        key, value = key.strip(), value.strip()
        if key not in KEEP and key != FOLDED:
            continue
        if value in ("", "|", ">", "|-", ">-", "|+", ">+"):
            sys.exit(f"{source}: write {key} on one line; these tools are sent a single-line value")
        if len(value) > 1 and value[0] == value[-1] == '"':
            try:
                value = json.loads(value)
            except ValueError:
                sys.exit(f"{source}: cannot read the double-quoted {key}")
        elif len(value) > 1 and value[0] == value[-1] == "'":
            value = value[1:-1].replace("''", "'")
        fields[key] = value
    return fields

def quoted(value):
    # A JSON string is a YAML double-quoted scalar.
    return json.dumps(value, ensure_ascii=False)

# Render everything in memory first, so a skill that fails a check stops the
# run before the destination is touched.
skills = sorted(d for d in os.listdir(f"{root}/skills") if os.path.isfile(f"{root}/skills/{d}/SKILL.md"))
rendered = []
for name in skills:
    source = f"skills/{name}/SKILL.md"
    target = target_name(name)
    if not VALID_NAME.fullmatch(target) or len(target) > 64:
        sys.exit(f"skills/{name}: the portable name {target} must be 1-64 lowercase letters, digits and single hyphens")
    text = portable(open(f"{root}/{source}", encoding="utf-8").read())
    m = re.match(r"---\n(.*?)\n---\n(.*)", text, re.S)
    if not m:
        sys.exit(f"{source}: no frontmatter")
    fields, body = frontmatter(source, m.group(1).splitlines()), m.group(2)
    # when_to_use is Claude-only; fold it into description so other tools still
    # see the trigger phrases (Agent Skills caps description at 1024 chars).
    description = " ".join(v for v in (fields.get("description", ""), fields.get("when_to_use", "")) if v)
    if not 1 <= len(description) <= 1024:
        sys.exit(f"{source}: description (with when_to_use) is {len(description)} chars; portable skills need 1 to 1024")
    kept = [f"name: {target}", f"description: {quoted(description)}"]
    if "argument-hint" in fields:
        kept.append(f"argument-hint: {quoted(fields['argument-hint'])}")
    # The skill folder is all these tools load: ../references/x.md and
    # ../../examples/y point outside it, references/x.md is the copy inside.
    body = re.sub(r"(?<![\w./-])(?:\.\./)+(references|examples)/", r"\1/", body)
    if "$ARGUMENTS" in body:
        body = ARGUMENTS_NOTE + body
    rendered.append((name, target, "---\n" + "\n".join(kept) + "\n---\n" + body, body))

os.makedirs(dest, exist_ok=True)
stale = [d for d in os.listdir(dest) if d == PREFIX or d.startswith(PREFIX + "-")]
# A previous render is replaced. A symlink, or the clone this script runs from,
# is somebody's own work: stop instead of deleting it.
source_root = os.path.realpath(root)
for d in stale:
    path = os.path.join(dest, d)
    real = os.path.realpath(path)
    if os.path.islink(path):
        sys.exit(f"render-skills: {path} is a symlink (an earlier link install). Remove it yourself, then run this again.")
    if source_root == real or source_root.startswith(real + os.sep):
        sys.exit(f"render-skills: {path} holds the repository this script runs from. Choose another destination or move the clone.")
for d in stale:
    shutil.rmtree(os.path.join(dest, d))

for name, target, text, body in rendered:
    out_dir = os.path.join(dest, target)
    os.makedirs(out_dir)
    with open(os.path.join(out_dir, "SKILL.md"), "w", encoding="utf-8") as f:
        f.write(text)
    for ref in sorted(set(re.findall(r"references/([A-Za-z0-9._-]+\.md)", body))):
        src = f"{root}/references/{ref}"
        if os.path.isfile(src):
            os.makedirs(os.path.join(out_dir, "references"), exist_ok=True)
            shutil.copyfile(src, os.path.join(out_dir, "references", ref))
    for rel in examples_for(body):
        target_file = os.path.join(out_dir, rel)
        os.makedirs(os.path.dirname(target_file), exist_ok=True)
        shutil.copy2(f"{root}/{rel}", target_file)   # copy2 keeps the executable bit on scripts
    for rel in tracked_files(f"skills/{name}/scripts"):
        target_file = os.path.join(out_dir, os.path.relpath(rel, f"skills/{name}"))
        os.makedirs(os.path.dirname(target_file), exist_ok=True)
        shutil.copy2(os.path.join(root, rel), target_file)
print(f"rendered {len(rendered)} skills into {dest}")
PY
