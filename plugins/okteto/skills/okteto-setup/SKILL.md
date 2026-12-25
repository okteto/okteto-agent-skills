---
name: okteto-setup
description: |
  Use to set up, complete, or speed up Okteto in a repo — "get this repo onto
  Okteto", "create an okteto.yaml", "add okteto test", "configure okteto up",
  "add preview environments", "review this manifest", "make my builds, deploys,
  or tests faster", "write the .dockerignore / .oktetoignore / .stignore". It
  works with or without an okteto.yaml / okteto.yml. It analyzes the repo,
  presents one plan with its questions, and changes nothing until the user
  confirms it. Do NOT use for daily work in a repo that is already set up
  (okteto), to fix a broken environment (okteto-troubleshoot), or to share a
  staging environment with Divert (okteto-divert).
license: Apache-2.0
---

# Okteto Setup

This skill takes a repo to the point where one command builds and deploys it, one command tests it, and both are fast. It writes the Okteto Manifest (`okteto.yaml`) and what goes with it: Dockerfile stages, ignore files, and CI workflows. It proves each part in the cluster before it starts the next one.

The starting point is one of these two:

- **No Okteto Manifest:** create it.
- **There is one:** keep it, and offer only what is missing or slow. Never rewrite a manifest that works to make it look like the examples.

## Side effects

| Action | When |
|---|---|
| Read files, `okteto validate`, `okteto context show`, `okteto endpoints`, read-only `kubectl` | On its own |
| Edit files of the repo; `okteto namespace create`, `okteto build`, `okteto deploy`, `okteto test` in the Namespace of the plan | After the user confirms the plan |
| `okteto up` | Only if the user accepts it when you ask: it's interactive, and it takes over a service |
| Commit, push, open a pull request, create secrets in the CI, delete the Namespace | Only if the user asks for it |
| `okteto feedback` | Only after the user reads the text and says yes. See [Feedback](#feedback) |
| `okteto destroy`, or any change, in a Namespace that this session didn't create | Never |

## Operating rules

1. **Change nothing before the user confirms the plan.** Steps 1 and 2 are read-only: no file edits, no new files, and no `okteto namespace create`, `okteto build`, `okteto deploy`, or `okteto test`. Every request starts with the plan, also a direct one, such as "fix the manifest" or "make it faster", and also when the change looks small or obvious: it asks for the result, and the user hasn't seen yet what changes in their repo.
2. **One confirmation is enough.** After it, apply the whole plan without asking at each step. Stop and ask again only if the plan changes.
3. **Trace everything to the repo.** Every service, version, port, path, and command comes from a file. Mark in the plan what you deduced. Never invent a version.
4. **Validate each step before the next one.** A manifest that passes `okteto validate` proves only its syntax. If a step fails, show the error of the CLI as it is, fix it within the plan, and run it again.
5. **Work in one Namespace, and name it in every command.** Use the one that the session start message gives you. Without it, use `<branch>-<6 random characters>`, and generate it only once. The plan only has its name: create it after the confirmation, with `okteto namespace create <ns> --use=false`. Pass `-n <ns>` to every `okteto` and `kubectl` command, except `okteto validate`, which only reads the file. This way you never change or use the current Namespace of the user.
6. **Ask for plain output:** `okteto build --progress plain`, and `--log-output plain` in the other commands.
7. **Don't print secrets.** When a variable is missing, name it, and let the user set it in the Okteto UI or in their CI.

## Start here

Run this first:

```bash
okteto context show
```

It says which Okteto instance you use, and the versions of the Okteto CLI.

- **`cliVersion` is older than `recommendedCliVersion`**, the version of the instance, in the first or the second number: suggest the upgrade. A difference in the third number doesn't matter. Add it to the questions of the plan, with both versions and the [install page](https://www.okteto.com/docs/get-started/install-okteto-cli/). The user does it: don't install anything.
- **There is no `cliVersion`:** the CLI is older than this skill, and the rest of the output is still valid. Suggest the upgrade in the same way.
- **The command fails:** show the error. Without a context, the user has to run `okteto context use <url>`, because it opens the browser.

## Step 1: Analyze the repo

Read [`references/discovery.md`](references/discovery.md) and build this model without changing anything:

1. **Services:** the ones built from source, with their folder, language, version, port, and start command. Databases, caches, and brokers with a published image are infrastructure: they're deployed, not developed.
2. **Deploy source:** a Helm chart, Kubernetes manifests, or a Compose file.
3. **Tests:** every command that the repo already uses, from its CI, `Makefile`, or `package.json`, and what each one needs: nothing, a database, or the application running.
4. **What Okteto has now:** the sections of the manifest, the ignore files, and the preview workflows.
5. **What is slow or fragile now**, against [`references/conventions.md`](references/conventions.md): a context without an allowlist, dependencies downloaded in each build, images without a version.

The test profiles need the Okteto CLI 3.26 or later: `okteto version`. Without a context you can still write the files, but say in the plan that nothing will be proved.

## Step 2: Present the plan, with its questions

Send **one message**, the last one of your turn, with these parts in this order. The user may not see what you wrote before it, so it has to be complete:

1. **What they get**, in two or three sentences, if the repo has no Okteto Manifest or no `test` section.
2. **The questions**, with your recommendation in each one.
3. **The plan**, which assumes your recommendations, and the diff of each Dockerfile that changes.
4. **A direct question:** whether to apply this plan as it is.

Then stop and wait.

### What they get

- `okteto deploy` builds and deploys **from the cluster**, so nobody installs `helm`, `kubectl`, or the compilers, and it works the same on a laptop, in CI, and for a coding agent.
- `okteto test` runs the tests **in the cluster**, next to the application: they reach its private services, and they keep their dependencies between runs.

### The questions

Ask the ones of this table when their condition is true, and others only if the repo doesn't answer them:

| Question | When | Recommend |
|---|---|---|
| What deploys the application? | Only with several candidates, or none | The one that the CI or the README uses. With none, a minimal `k8s.yml`: a Deployment and a Service for each service, for development only |
| Which tests, and when does each one run? | If there are tests, and the manifest doesn't say when to run each one, also when it already has a `test` section | The table below |
| Configure `okteto up` now? | Always, if there is no `dev` section | Leave it for later if coding agents do most of the work: they don't need it. Configure it if people will edit code with hot reload |
| Measure and optimize now? | Always | Later for a first setup: the best practices are already in the first draft. Now if the user came because something is slow |

For the tests, propose a table like this one with the real commands, and let the user change it:

| Test | Command | Profile | When it runs |
|---|---|---|---|
| `lint`, `unit` | from the repo | none | In every iteration |
| `integration` | from the repo | `integration` | When the change is done |
| `e2e` | from the repo | `e2e` | Before opening the pull request |

`okteto test` runs the tests without a profile, and `--profile` adds the others. The manifest has no field for the moment, so write it as a **comment above each test**. Agents and people read it there.

### The plan

```
Okteto setup for <repo>

Today:          <what exists, or "no Okteto Manifest">
Services:       <name>: <folder>, <language and version>, port <port>
Infrastructure: <databases, caches, brokers>
Namespace:      <ns>

Steps
1. Build:       <images> - <files that change>
2. Deploy:      <chart | manifests | Compose> - <files that change>
3. Test:        <tests, with their profile and when they run>
4. okteto up:   <services> | later
5. Previews:    <workflow files> | later
6. Optimize:    now | later
Divert:         not needed | worth it, with the okteto-divert skill, because <reason>

Files:          <path> - new | changed: <one line>
Deduced:        <what no file confirms>
```

- Offer all the steps, and let the user choose. Leave out the ones that already exist and are fine.
- If a Dockerfile changes, say why. Usually it's a `dev` stage and cache mounts. The production stage keeps doing what it did.
- Recommend Divert only from about 20 services, or when several teams already share a staging environment.

## Step 3: Apply the plan, step by step

**If the user chose to measure and the repo already builds with Okteto, measure before the first change**, with [`references/optimization.md`](references/optimization.md). Later there's no "before" to compare with. Never run `--no-cache` alone: it empties the cache that the whole team shares, and the reference has the way to avoid it.

Follow [`references/conventions.md`](references/conventions.md) for each section, and [`references/languages.md`](references/languages.md) for the images, caches, commands, and debuggers of each language.

| Step | Write | It's done when |
|---|---|---|
| 1. Build | `build`, Dockerfile stages, `.dockerignore` | `okteto validate` and `okteto build -n <ns> --progress plain` pass |
| 2. Deploy | `deploy`, `[deploy]` and `[destroy]` in `.oktetoignore` | `okteto deploy -n <ns> --wait` passes, the pods are ready, and an endpoint of `okteto endpoints -n <ns>` answers what the application should answer |
| 3. Test | `test`, `[test]` in `.oktetoignore` | `okteto test -n <ns>` passes, also with each profile. The number of tests that ran is the one you expect, not zero |
| 4. `okteto up` | `dev`, `.stignore` | See below |
| 5. Previews | The CI workflows, from [`references/previews.md`](references/previews.md) | The workflow is valid. It runs for real in the first pull request, so say that it isn't proved |

**Don't wait for a pod that will never start.** `okteto deploy --wait` waits for 5 minutes, or for its `--timeout`. In the first deploy, run it in the background if you can, and look at `kubectl get pods -n <ns>` after a minute: with `ImagePullBackOff`, `CrashLoopBackOff`, or `CreateContainerConfigError`, find the cause now, with the `okteto-troubleshoot` skill.

A test that already failed before your change isn't yours to fix: check it, report it, and continue. The same for an image or a repository of packages that no longer exists: fix only what stops the plan, and say it in the report.

**To validate `okteto up`**, ask first: the developer can run `okteto up <service> -n <ns>` in their terminal, which is better, or you can run it. If they prefer you to do it, `.stignore` must exist, because otherwise the CLI asks for it and waits. Then:

1. Run `okteto up <service> -n <ns> --log-output plain` in the background, and wait for the application to start.
2. Change a visible line, and check that the endpoint shows it without a deploy. Undo the change.
3. Always end with `okteto down <service> -n <ns>`, also when something fails.

## Step 4: Measure and optimize

Only if the user chose it. Follow [`references/optimization.md`](references/optimization.md): measure three scenarios, change one thing at a time, keep only what improves, and report a table with before and after. Don't promise a number before you measure it.

Some improvements are bigger than this skill: Volume Snapshots instead of seed scripts, a distributed cache, or Divert. Recommend them with the reason, and don't apply them.

## Step 5: Report

1. What works now, with its evidence: images, endpoints, tests that ran, and the link to the Namespace, `<okteto URL>/spaces/<ns>`.
2. The files that changed, and what you couldn't prove.
3. The commands of every day: `okteto deploy --wait`, `okteto test`, and `okteto test --profile <name>` with its moment.
4. **What was left for later.** Ask again whether to do it now, `okteto up` and the optimization included.
5. Ask whether to delete the Namespace. Don't commit or push unless the user asks.

## Feedback

If **this skill** or Okteto made you fail, such as an instruction that doesn't work as it's written, or something that the user had to correct, offer to tell the Okteto team. Do it once, after the task, and never for a mistake in the code of the user.

1. Write a few lines: the name of this skill, `okteto-setup`, what it or the command says, what happened, and what worked. Leave out code, secrets, URLs, and the names of the company, the repo, the services, and the Namespaces.
2. Show the exact text, and ask if you can send it. Say also that they can send any other feedback themselves with `okteto feedback "<text>"`. An answer to another question isn't a yes.
3. Only after a yes, send it in single quotes, so the shell doesn't run or change anything in the text. For that, write the text without apostrophes:

```bash
okteto feedback '<the text>'
```

If nobody can answer, don't send it: put the text in the report. If the command fails, don't try again: give the user the text and the link to [open an issue](https://github.com/okteto/okteto-agent-skills/issues), which is public.

## Without anybody to answer

In CI, or in a session started from a ticket, nobody confirms the plan. If the request asks to set up the repo, work in a new branch with your recommendations, and open a pull request with the plan, the evidence, and the decisions to review: the pull request is the confirmation. Never merge it. Leave `okteto up` out, because it can't be proved. If the request asks only for a plan or a review, the plan is the deliverable.

## Common mistakes

- **Developing against a published image.** `dev` is for the services with their source in the repo, not for the databases.
- **A name in `dev` that doesn't exist.** It's the name of the Deployment or StatefulSet, or of the Compose service.
- **A Compose file for laptops, deployed as it is.** Source mounts hide the code of the image, and ports with an address, such as `127.0.0.1:9229:9229`, are rejected. See [`references/conventions.md`](references/conventions.md#deploy).
- **A deploy that uses an old image.** Pass `${OKTETO_BUILD_<NAME>_IMAGE}` to the chart or to the manifests.
- **`.stignore` and `.dockerignore` written the same way.** In `.dockerignore` the last rule that matches wins. In `.stignore` it's the first one.
- **A green test that ran nothing**, because `.oktetoignore` left the test files out.
