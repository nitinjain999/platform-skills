#!/usr/bin/env bash
# Local approximation of the Claude plugin directory's text checks, for the
# Markdown the directory editions ship (plugins/directory/*). The directory's own
# detectors are not published; each pattern here is one it has blocked us on.
# A clean run here is necessary, not sufficient: validate in the directory too.
#
#   credential   a doc or command that reads a credential from the user's machine:
#                a credential-named variable ($DT_API_TOKEN, ${GITHUB_TOKEN},
#                process.env.API_KEY, {{ env.X_PASSWORD }}), a command that prints
#                one (gh auth token, aws ecr get-login-password, gcloud ... print-
#                access-token), a credential file (~/.aws/credentials), or a
#                Secret decoded with base64 -d. Fix: a literal placeholder such as
#                YOUR_DT_API_TOKEN, or a flow that never handles the value.
#   download-run a command that downloads code and runs it (curl | sh, bash <(curl),
#                iex (irm ...), kubectl apply -f https://..., or a download chained
#                to chmod +x / install / ./), a `git clone https://...` command
#                (both files that had one were refused, whatever followed it),
#                and a bare download command quoted as shorthand, as in
#                "L7 response (`curl -v`)". Fix: link the tool's install docs, or
#                say the step in words.
#   permission   text that approves tool calls or loosens Claude's permission
#                prompts or sandbox (permissionDecision "allow", bypassPermissions,
#                --dangerously-skip-permissions).
#
# A credential match whose line carries YOUR_, EXAMPLE or REDACTED is a placeholder
# and passes. The other two categories have no such pass: the directory refused
# `git clone https://github.com/YOUR_ORG/YOUR_REPO.git`.
#
# Usage: bash scripts/directory-scan.sh <file>...
#   Prints file:line: category: matched text. Exits 1 on any finding, 0 otherwise.
set -euo pipefail
export LC_ALL=C

[ $# -gt 0 ] || { echo "usage: $0 <file>..." >&2; exit 2; }

CRED='\$\{?[A-Z0-9_]*(TOKEN|API_KEY|APIKEY|SECRET|PASSWORD|PASSWD|PASS|_PAT|CREDENTIALS?)\}?\b'
CRED+='|\{\{ ?env\.[A-Za-z0-9_]*(TOKEN|KEY|SECRET|PASSWORD|USERNAME)'
CRED+='|process\.env\.[A-Z0-9_]*(KEY|TOKEN|SECRET|PASSWORD)'
CRED+='|os\.environ(\.get)?[[(][^])]*(KEY|TOKEN|SECRET|PASSWORD)'
CRED+='|\bGITHUB_PAT\b'
CRED+='|gh auth token|get-login-password|print-access-token|get-access-token|configure export-credentials'
CRED+='|~/\.(aws/credentials|docker/config\.json|netrc|npmrc|git-credentials)'
CRED+='|base64 (-d|--decode)'
CRED+='|security find-generic-password'

DL='(curl|wget)\b[^|;]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z|da)?sh\b'
DL+='|(curl|wget)\b[^|;]*\|[[:space:]]*(sudo[[:space:]]+)?(python3?|perl|ruby|node)\b'
DL+='|(ba)?sh[[:space:]]+<\([[:space:]]*(curl|wget)'
DL+='|\b(iex|Invoke-Expression)\b.*\b(irm|iwr|Invoke-RestMethod|Invoke-WebRequest|DownloadString)\b'
DL+='|kubectl[[:space:]]+(apply|create)[[:space:]]+(-[fk]|--filename)[[:space:]]+https?://'
DL+='|(curl|wget)\b.*&&.*(chmod[[:space:]]+\+?[0-7]*x|sudo[[:space:]]+(mv|install|cp)|install[[:space:]]+-m|[[:space:]]\./[A-Za-z])'
DL+='|git[[:space:]]+clone[[:space:]][^|;&]*https?://'
DL+='|\([[:space:]]*`(curl|wget)\b[^`]*`[[:space:]]*\)'

# Quoted, escaped (\"allow\") and single-quoted forms all count.
Q="'"
PERM='permissionDecision[\\"'"$Q"']*[[:space:]]*[:=][[:space:]]*[\\"'"$Q"']*allow'
PERM+='|"behavior"[[:space:]]*:[[:space:]]*"allow"'
PERM+='|bypassPermissions|dangerously-skip-permissions|skipDangerousModePermissionPrompt'
PERM+='|"defaultMode"[[:space:]]*:[[:space:]]*"(acceptEdits|bypassPermissions)"'

status=0
scan() { # scan <category> <regex> <file>
  local hits
  local rc=0
  hits="$(grep -nEo -- "$2" "$3" 2>/dev/null)" || rc=$?
  if [ "$rc" -gt 1 ]; then
    echo "directory-scan: grep failed on $3 (exit $rc)" >&2
    exit 2
  fi
  [ -n "$hits" ] || return 0
  while IFS= read -r hit; do
    local line="${hit%%:*}" text
    text="$(sed -n "${line}p" "$3")"
    if [ "$1" = credential ]; then
      case "$text" in *YOUR_*|*EXAMPLE*|*REDACTED*) continue ;; esac
    fi
    printf '%s:%s: %s: %s\n' "$3" "$line" "$1" "${hit#*:}"
    status=1
  done <<< "$hits"
}

for f in "$@"; do
  [ -f "$f" ] || { echo "❌ not a file: $f" >&2; exit 2; }
  scan credential "$CRED" "$f"
  scan download-run "$DL" "$f"
  scan permission "$PERM" "$f"
done
exit "$status"
