#!/usr/bin/env bash
set -euo pipefail

case "$REL_PATH" in
  /*) SRC="$REL_PATH" ;;
  . | ./) SRC="$BASE_DIR/$REPO_NAME" ;;
  *) SRC="$BASE_DIR/${REL_PATH#./}" ;;
esac
if [ ! -d "$SRC" ]; then echo "SKIPPED: no folder $SRC"; exit 0; fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat >"$TMP/askpass.sh" <<'ASK'
#!/bin/sh
case "$1" in *Username*) printf '%s\n' "$GITEA_USER" ;; *) printf '%s\n' "$GITEA_SECRET" ;; esac
ASK
chmod 700 "$TMP/askpass.sh"
export GIT_ASKPASS="$TMP/askpass.sh" GIT_TERMINAL_PROMPT=0
export GIT_AUTHOR_NAME="$GITEA_USER" GIT_COMMITTER_NAME="$GITEA_USER"
export GIT_AUTHOR_EMAIL="$GITEA_USER@homelab.local" GIT_COMMITTER_EMAIL="$GITEA_USER@homelab.local"

FLAGS=()
[ "$FORCE" = true ] && FLAGS+=(--force)

remote_head() { git ls-remote "$REMOTE_URL" "refs/heads/$BRANCH" | cut -f1; }

# Source is already a git repository
if [ -d "$SRC/.git" ]; then
  sgit() { git -C "$SRC" -c safe.directory="$SRC" "$@"; }
  sgit add -A
  sgit diff --cached --quiet || sgit commit -qm "chore($REPO_NAME): sync local changes"
  if sgit rev-parse --verify -q HEAD >/dev/null; then
    before="$(remote_head)"
    sgit push ${FLAGS[@]+"${FLAGS[@]}"} "$REMOTE_URL" "HEAD:refs/heads/$BRANCH"
    [ "$before" = "$(remote_head)" ] || echo CHANGED
    exit 0
  fi
fi

# Plain directory: snapshot on top of the remote branch history
WORK="$TMP/work"
if [ -n "$(remote_head)" ]; then
  git clone -q --branch "$BRANCH" "$REMOTE_URL" "$WORK"
else
  git init -q "$WORK"
  git -C "$WORK" symbolic-ref HEAD "refs/heads/$BRANCH"
  git -C "$WORK" remote add origin "$REMOTE_URL"
fi

find "$WORK" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
# Only files tracked by Git are copied, so ignored keys and data stay behind
git -C "$SRC" -c safe.directory='*' ls-files -z >"$TMP/files"
test -s "$TMP/files" || { echo "No tracked files in $SRC; commit them first" >&2; exit 1; }
tar -C "$SRC" --null -T "$TMP/files" -cf - | tar -C "$WORK" -xf -
git -C "$WORK" add -A -f

if ! git -C "$WORK" diff --cached --quiet; then
  git -C "$WORK" commit -qm "chore($REPO_NAME): sync homelab service"
  git -C "$WORK" push -q origin "$BRANCH"
  echo CHANGED
fi