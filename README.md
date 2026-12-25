# Okteto Skills for AI Agents

Teach your coding agent to work with [Okteto](https://www.okteto.com): build, deploy, and test every change in a Kubernetes cluster, in a Namespace of its own, and report the result with a link.

The skills use the open [Agent Skills](https://agentskills.io) format, so they work in Claude Code, Cursor, OpenAI Codex, GitHub Copilot, Gemini CLI, and [many more](https://agentskills.io/clients).

## Install

You need the [Okteto CLI](https://www.okteto.com/docs/get-started/install-okteto-cli/) 3.26 or later, connected to your Okteto instance. With an older CLI than the one of your instance, the agent suggests the upgrade.

| Your agent | Install |
|---|---|
| **Claude Code** | `/plugin marketplace add okteto/okteto-agent-skills`, and then `/plugin install okteto` |
| **Cursor, Codex, Copilot, Gemini CLI, and others** | `npx skills add okteto/okteto-agent-skills` |
| **An agent that only reads `AGENTS.md`** | Copy the content of [`agents/AGENTS.md`](agents/AGENTS.md) to the `AGENTS.md` of your repo |

The plugin for Claude Code also has [hooks](#hooks).

## Start

1. **Set up your repo, once:** "Set up this repo with Okteto". The agent analyzes it, shows you a plan with its questions, and changes nothing until you confirm it.
2. **Work as always:** "Add rate limiting to the rentals endpoint". The agent creates a Namespace, and repeats deploy and test until everything passes. Then it gives you the tests, the endpoints, and the link to the Namespace.

## Skills

| Skill | Use it to | Example |
|---|---|---|
| [`okteto`](plugins/okteto/skills/okteto/SKILL.md) | Change the code and prove it in the cluster, every day | "Fix the login bug" |
| [`okteto-setup`](plugins/okteto/skills/okteto-setup/SKILL.md) | Create the Okteto Manifest, complete it with tests, `okteto up`, or Preview Environments, and make builds and deploys faster, with measurements | "Make our builds faster" |
| [`okteto-troubleshoot`](plugins/okteto/skills/okteto-troubleshoot/SKILL.md) | Find why a deploy, a pod, an endpoint, or `okteto up` fails | "My files don't synchronize" |
| [`okteto-divert`](plugins/okteto/skills/okteto-divert/SKILL.md) | Deploy only the services that you change, and share the rest, with [Divert](https://www.okteto.com/docs/application-environments/divert/) | "Migrate this repo to Divert" |

Agents choose the skill from your request. You don't have to name it.

### What the agent does on its own

| | |
|---|---|
| **On its own** | Read, edit the code of the task, and build, deploy, and test in the Namespace that it created for the session |
| **After you confirm a plan** | Change your Okteto Manifest, Dockerfiles, charts, or CI |
| **Only if you ask for it** | Commit, push, open a pull request, deploy a Preview Environment, delete its Namespace |
| **Never** | Delete what it didn't create, or change your current Namespace |

If you run `okteto up`, the agent only edits the code: File Sync and hot reload do the rest.

## Hooks

Only in the plugin for Claude Code. They check the most important rules without depending on the model:

- **At the start of a session**, in a repo with an Okteto Manifest, the agent receives the name of its Namespace: the branch and a short ID of the session, such as `fix-login-3f9a1c`.
- **`okteto up` asks you first**, because it's interactive and usually hangs the agent.
- **`okteto destroy`, `okteto preview destroy`, and `okteto namespace delete` ask you first.** A pipeline that owns its environments can allow them with `OKTETO_ALLOW_AGENT_DESTROY=1`.
- **A command without `-n`** reminds the agent to use its Namespace.

If a hook can't read its input, it lets the command run. They need a POSIX shell: macOS, Linux, or WSL.

## In CI

[`examples/ticket-to-pr.yml`](examples/ticket-to-pr.yml) is a GitHub Actions workflow that goes from an issue to a pull request, tested in its own Namespace. [`examples/README.md`](examples/README.md) explains the secrets, the cleanup, and the security.

## Upgrade from 1.x

Version 2.0 has four skills instead of six, and no commands:

| Before | Now |
|---|---|
| `okteto-onboarding`, `okteto-manifest-optimizer`, `/dev-setup` | `okteto-setup` |
| `okteto-debugging`, `/debug-env` | `okteto-troubleshoot` |
| `okteto-preview` | `okteto`, to deploy one by hand, and `okteto-setup`, to configure it in the CI |
| `copilot/copilot-instructions.md` | `npx skills add okteto/okteto-agent-skills`, or `agents/AGENTS.md` |

With `npx skills`, delete the old ones: `npx skills remove okteto-onboarding okteto-manifest-optimizer okteto-debugging okteto-preview`.

## Turn the skills off in one repo

| Installed with | Run it in the repo |
|---|---|
| The plugin for Claude Code | `claude plugin disable okteto@okteto-plugins --scope local`, and start a new session. It's only for you: `--scope project` turns it off for your team. `claude plugin enable` turns it on again |
| `npx skills`, in Claude Code | The menu of `/skills` |
| `npx skills`, in Gemini CLI | `/skills disable <skill> --scope workspace`, for each skill |
| `npx skills`, in Codex | `enabled = false` for the skill in [`~/.codex/config.toml`](https://learn.chatgpt.com/docs/build-skills). It applies to all your repos |

For only one session, tell the agent not to use Okteto.

## Feedback

If a skill makes the agent fail, the agent offers to tell us. It shows you the text, and sends it with `okteto feedback` only if you say yes. You can also run that command yourself, or [open an issue](https://github.com/okteto/okteto-agent-skills/issues), without tokens or private names because it's public.

## Develop the skills

Load the plugin from your clone:

```
claude --plugin-dir <your clone>/plugins/okteto
```

Test it:

| Command | What it checks | Needs |
|---|---|---|
| `tests/run-evals.sh --layer hooks` | The hooks, and that every command and flag in the skills exists in the Okteto CLI | `bash`, `jq`, and `okteto` for the second part |
| `tests/run-evals.sh --layer wiring` | The hooks in a real session of Claude Code, with a mock model | `claude`, `python3` |
| `tests/run-evals.sh --layer agent` | What a real model does with the skills, in the repos of `tests/fixtures/` and with a fake `okteto` | `claude` with a session or `ANTHROPIC_API_KEY` |

`--scenario <name>` runs only one scenario of the `agent` layer, and `CLAUDE_EVAL_MODEL` changes the model. `OKTETO_EVAL_DOCS_URL` reads the docs from another place, such as the preview of a pull request. A model doesn't always answer the same: if a scenario fails, read its transcript, in the folder that the command prints at the end.

---

_Open source, Apache-2.0. It's separate from the Okteto product, and the support SLAs don't cover it._
