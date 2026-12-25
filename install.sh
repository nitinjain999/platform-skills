#!/usr/bin/env bash
# Install platform-skills integrations from a local clone.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="$PWD"
SKILLS_DIR=".agents/skills"
INSTALL_CLAUDE=0
INSTALL_CODEX=0
INSTALL_CURSOR=0
INSTALL_COPILOT=0
INSTALL_SKILLS=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Install platform-skills integrations from this local clone.

Options:
  --all                 Install Claude, Codex, Cursor, Copilot, and portable skills
  --claude              Install the Claude Code plugin from this project's marketplace
                        (needs the claude CLI)
  --codex               Link this repo into ${CODEX_HOME:-$HOME/.codex}/skills
  --cursor              Copy Cursor rules into the target project
  --copilot             Copy GitHub Copilot instructions into the target project
  --skills              Render every skill into the target project as
                        platform-skills-<name>/SKILL.md. GitHub Copilot (VS Code,
                        Copilot CLI, cloud agent), Cursor and Codex read them.
  --skills-dir PATH     Where --skills writes, relative to the target unless absolute
                        (default: .agents/skills; .github/skills also works for Copilot)
  --target PATH         Project path for the Cursor, Copilot and skills files
                        (default: current directory)
  -h, --help            Show this help

Examples:
  ./install.sh --skills --copilot --target ../your-project
  ./install.sh --skills --skills-dir .github/skills --target ../your-project
  ./install.sh --cursor --target ../your-project
  ./install.sh --codex
  ./install.sh --all --target ../your-project
EOF
}

log() {
  printf '==> %s\n' "$1"
}

backup_if_changed() {
  local src="$1"
  local dest="$2"

  if [ -f "$dest" ] && ! cmp -s "$src" "$dest"; then
    # mktemp gives each backup a unique name; a fixed .bak would be overwritten on the next run.
    local bak
    bak="$(mktemp "${dest}.bak.XXXXXX")"
    cp -p "$dest" "$bak"
    log "Backed up existing ${dest#$TARGET_DIR/} to ${bak#$TARGET_DIR/}"
  fi
}

copy_file() {
  local src="$1"
  local dest="$2"

  mkdir -p "$(dirname "$dest")"
  backup_if_changed "$src" "$dest"
  cp "$src" "$dest"
  log "Installed ${dest#$TARGET_DIR/}"
}

install_claude() {
  # `claude plugin install` takes a plugin from a marketplace, not a folder.
  if command -v claude >/dev/null 2>&1; then
    log "Installing the Claude Code plugin from the platform-skills marketplace"
    claude plugin marketplace add nitinjain999/platform-skills \
      || log "Could not add the marketplace (it may already be added); trying the install"
    claude plugin install platform-skills@platform-skills
  else
    cat <<EOF
Claude CLI not found. After setting up Claude Code, run:

  claude plugin marketplace add nitinjain999/platform-skills
  claude plugin install platform-skills@platform-skills

To try this clone for one session without installing it:

  claude --plugin-dir "$ROOT_DIR"
EOF
  fi
}

install_codex() {
  local codex_home="${CODEX_HOME:-$HOME/.codex}"
  local skills_dir="$codex_home/skills"
  local dest="$skills_dir/platform-skills"

  mkdir -p "$skills_dir"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    cat <<EOF
Codex skill path already exists and is not a symlink:
  $dest

Leaving it in place. To use this clone, move the existing directory aside and rerun:
  ./install.sh --codex
EOF
    return 0
  fi

  ln -sfn "$ROOT_DIR" "$dest"
  log "Linked Codex skill at $dest"
}

install_cursor() {
  copy_file "$ROOT_DIR/.cursorrules" "$TARGET_DIR/.cursorrules"
  mkdir -p "$TARGET_DIR/.cursor/rules"

  local rule
  for rule in "$ROOT_DIR"/.cursor/rules/*.mdc; do
    copy_file "$rule" "$TARGET_DIR/.cursor/rules/$(basename "$rule")"
  done
}

install_copilot() {
  copy_file "$ROOT_DIR/.github/copilot-instructions.md" "$TARGET_DIR/.github/copilot-instructions.md"
}

install_skills() {
  local dest
  case "$SKILLS_DIR" in
    /*) dest="$SKILLS_DIR" ;;
    *)  dest="$TARGET_DIR/$SKILLS_DIR" ;;
  esac
  bash "$ROOT_DIR/scripts/render-skills.sh" "$dest"
  log "Installed skills into ${dest#$TARGET_DIR/}/ (platform-skills-<name>)"
}

if [ "$#" -eq 0 ]; then
  usage
  exit 0
fi

while [ "$#" -gt 0 ]; do
  case "$1" in
    --all)
      INSTALL_CLAUDE=1
      INSTALL_CODEX=1
      INSTALL_CURSOR=1
      INSTALL_COPILOT=1
      INSTALL_SKILLS=1
      ;;
    --claude)
      INSTALL_CLAUDE=1
      ;;
    --codex)
      INSTALL_CODEX=1
      ;;
    --cursor)
      INSTALL_CURSOR=1
      ;;
    --copilot)
      INSTALL_COPILOT=1
      ;;
    --skills)
      INSTALL_SKILLS=1
      ;;
    --skills-dir)
      if [ "${2:-}" = "" ]; then
        echo "ERROR: --skills-dir requires a path" >&2
        exit 2
      fi
      SKILLS_DIR="$2"
      shift
      ;;
    --target)
      if [ "${2:-}" = "" ]; then
        echo "ERROR: --target requires a path" >&2
        exit 2
      fi
      if [ ! -d "$2" ]; then
        echo "ERROR: --target directory does not exist: $2" >&2
        exit 2
      fi
      TARGET_DIR="$(cd "$2" && pwd)"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [ "$INSTALL_CLAUDE" -eq 0 ] && [ "$INSTALL_CODEX" -eq 0 ] && [ "$INSTALL_CURSOR" -eq 0 ] && [ "$INSTALL_COPILOT" -eq 0 ] && [ "$INSTALL_SKILLS" -eq 0 ]; then
  usage
  exit 0
fi

[ "$INSTALL_CLAUDE" -eq 1 ] && install_claude
[ "$INSTALL_CODEX" -eq 1 ] && install_codex
[ "$INSTALL_CURSOR" -eq 1 ] && install_cursor
[ "$INSTALL_COPILOT" -eq 1 ] && install_copilot
[ "$INSTALL_SKILLS" -eq 1 ] && install_skills

echo
echo "Done. Try:"
[ "$INSTALL_CLAUDE" -eq 1 ] && echo "  Claude Code:   /platform-skills:preflight ."
[ "$INSTALL_SKILLS" -eq 1 ] && echo "  Copilot:       /platform-skills-preflight .   (commit the skills folder so the cloud agent and your team get it)"
[ "$INSTALL_SKILLS" -eq 1 ] && echo "  Codex:         \$platform-skills-preflight"
[ "$INSTALL_CODEX" -eq 1 ] && echo "  Codex:         Use \$platform-skills to review this Terraform change for blast radius and rollback."
[ "$INSTALL_COPILOT" -eq 1 ] || [ "$INSTALL_CURSOR" -eq 1 ] && echo "  Chat:          Review this Deployment for production readiness."
exit 0
