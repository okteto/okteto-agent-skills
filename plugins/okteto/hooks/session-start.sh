#!/usr/bin/env bash
# SessionStart hook for the okteto plugin.
#
# Skill activation is otherwise probabilistic (the model matches the skill
# description against the conversation). This hook makes it deterministic:
# when the project has an Okteto manifest, every session starts knowing it,
# with the name of its own Namespace: <branch>-<first 6 characters of the
# session ID>. The name is kept in the Git folder, because this hook runs again
# when a session is resumed or compacted, maybe on another branch.
#
# Stdout from a SessionStart hook is added to the session context.

[ -f okteto.yaml ] || [ -f okteto.yml ] || exit 0

# Read the input until it ends, or for 2 seconds at most: a hook must never hang
# the start of a session.
input=""
[ -t 0 ] || IFS= read -r -t 2 -d '' input
if command -v jq >/dev/null 2>&1; then
  session=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
else
  session=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)
fi

short=$(printf '%s' "$session" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9' | cut -c1-6)
ns=""
if [ -n "$short" ]; then
  file=$(git rev-parse --git-path "okteto-namespace-$short" 2>/dev/null)
  [ -n "$file" ] && [ -f "$file" ] && ns=$(head -1 "$file")
  if [ -z "$ns" ]; then
    branch=$(git branch --show-current 2>/dev/null)
    [ -n "$branch" ] || branch=$(basename "$PWD")
    # 30 characters: the hostname of an endpoint has the names of the service
    # and of the Namespace, and it's limited to 63.
    branch=$(printf '%s' "$branch" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]/-/g; s/--*/-/g; s/^-//' | cut -c1-30 | sed 's/-$//')
    ns="${branch:+$branch-}$short"
    [ -n "$file" ] && printf '%s\n' "$ns" > "$file" 2>/dev/null
  fi
fi

echo "This project uses Okteto (manifest found at the repo root). Load the okteto skill before you change or test the code, and treat Okteto as part of the definition of done: verify each change in an Okteto environment ('okteto deploy --wait', then 'okteto test'). Don't install dependencies or run the tests of the project on this computer: 'okteto test' runs them in the cluster. Read okteto.yaml to discover the services and the tests. 'okteto up' is interactive: the developer runs it in their terminal."
if [ -n "$ns" ]; then
  # A session that created the manifest already has a Namespace of its own.
  echo "The Okteto Namespace of this session is '$ns', unless this conversation already created another one: then continue with that one. Create it before the first deploy, not before, with 'okteto namespace create $ns --use=false', and pass '-n $ns' to every okteto and kubectl command. If the developer has 'okteto up' running, work in their Namespace instead."
fi
exit 0
