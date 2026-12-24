#!/usr/bin/env bash
# PreToolUse guard for the okteto plugin.
#
# The okteto skill teaches three rules; this hook checks them mechanically, in
# case the model forgets them:
#
#   1. `okteto up` is interactive and hangs a non-interactive shell. Ask the
#      developer, with the alternatives in the reason. With nobody to answer,
#      as in CI, Claude Code doesn't run a command that needs an answer.
#   2. `okteto destroy` / `okteto preview destroy` / `okteto namespace delete`
#      are destructive. Require user confirmation, unless the environment
#      pre-authorizes teardown by setting OKTETO_ALLOW_AGENT_DESTROY=1|true
#      (the "explicit cleanup policy" case from the skills, e.g. a
#      pipeline-owned preview env).
#
#   3. An okteto or kubectl command without a Namespace goes to the current one
#      of the developer. Remind it to the agent, and don't stop the command.
#
# Fails open: on any parse problem the command is allowed, so this hook can
# never break a session. It only ever tightens `okteto` invocations.

input=$(cat)

if command -v jq >/dev/null 2>&1; then
  cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)
else
  # Crude fallback when jq is unavailable: pull the first "command" value out
  # of the raw JSON. Best effort only — the fail-open default covers the rest.
  cmd=$(printf '%s' "$input" | sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)
fi

[ -n "$cmd" ] || exit 0

emit() { # $1 = permissionDecision, $2 = reason (no double quotes allowed)
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"%s","permissionDecisionReason":"%s"}}\n' "$1" "$2"
  exit 0
}

# Help output is harmless — let usage lookups through.
case "$cmd" in
  *--help*|*" -h"*) exit 0 ;;
esac

if printf '%s' "$cmd" | grep -qE 'okteto[[:space:]]+up([[:space:]]|$)'; then
  emit ask "okteto up is interactive and usually hangs the agent. To check a change, use okteto deploy --wait and okteto test instead. For live development, it works better if the developer runs it in their own terminal. Approve it only if you want the agent to run it."
fi

if printf '%s' "$cmd" | grep -qE 'okteto[[:space:]]+((preview[[:space:]]+)?destroy([[:space:]]|$)|namespace[[:space:]]+delete)'; then
  case "$OKTETO_ALLOW_AGENT_DESTROY" in
    1|true) exit 0 ;;
  esac
  emit ask "Destructive okteto command. Per the okteto skill cleanup rules, teardown needs explicit authorization: the developer confirms it, or the environment sets OKTETO_ALLOW_AGENT_DESTROY=1 (e.g. a pipeline that owns its preview environment)."
fi

re='(^|[[:space:];&|(])(okteto[[:space:]]+(deploy|build|test|endpoints|logs|exec|status|down)|kubectl[[:space:]]+(get|describe|logs|top|events))([[:space:]]|$)'
if { [ -f okteto.yaml ] || [ -f okteto.yml ]; } && printf '%s' "$cmd" | grep -qE "$re" \
  && ! printf '%s' "$cmd" | grep -qE '(^|[[:space:]])(-n|--namespace|-A|--all-namespaces)([[:space:]=]|$)'; then
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"%s"}}\n' \
    "This command has no -n flag, so it uses the current Namespace of the developer. Pass -n with the Namespace of this session, unless the user asked for the current one."
fi

exit 0
