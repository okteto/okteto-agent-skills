---
name: okteto
description: |
  Use for any change, test, or question in a repo that has an okteto.yaml /
  okteto.yml: implement a feature or fix a bug and prove it, deploy the
  application, run its tests, get its URL, or share a branch in a Preview
  Environment. Use it also before you run kubectl, helm, docker build, or a
  local test command in such a repo, when the user mentions Okteto, okteto up,
  or a Namespace, and to send feedback to the Okteto team. Do NOT use to create or optimize the Okteto Manifest
  (okteto-setup), to fix an environment that doesn't work (okteto-troubleshoot),
  or to set up Divert (okteto-divert).
license: Apache-2.0
---

# Okteto

The application of this repo runs in a Kubernetes cluster, in a Namespace of its own, and Okteto builds, deploys, and tests it there. This skill is the daily loop: change the code, deploy it, test it, and repeat until it passes. **A change isn't done until it runs in the cluster and its tests pass.**

## Side effects

| Action | When |
|---|---|
| Edit the code of the task; read-only commands of `okteto` and `kubectl` | On its own |
| `okteto namespace create`, `okteto deploy`, `okteto build`, `okteto test` in the Namespace of the session | On its own |
| Anything that changes a Namespace that this session didn't create, such as the one of the developer or `staging` | Only if the user asks for it |
| `okteto up` | Only if the user accepts it. See [`okteto up`](#okteto-up) |
| Commit, push, open a pull request, deploy a Preview Environment | Only if the user or the task asks for it |
| `okteto destroy`, `okteto namespace delete` | Ask at the end, and only for what this session created |
| `okteto feedback` | Only after the user reads the text and says yes. See [Feedback](#feedback) |
| `kubectl apply`, `helm upgrade`, `docker build` | Never: everything goes through Okteto, so it knows what is deployed |

## Start here

Run this first:

```bash
okteto context show
```

It says which Okteto instance you use, and the versions of the Okteto CLI.

- **`cliVersion` is older than `recommendedCliVersion`**, the version of the instance, in the first or the second number: suggest the upgrade. A difference in the third number doesn't matter. Don't stop the task to ask: write it in the [report](#step-5-report), with both versions and the [install page](https://www.okteto.com/docs/get-started/install-okteto-cli/). The user does it: don't install anything.
- **There is no `cliVersion`:** the CLI is older than this skill, and the rest of the output is still valid. Suggest the upgrade in the same way.
- **The command fails:** show the error. Without a context, the user has to run `okteto context use <url>`, because it opens the browser.

## Step 1: Read the manifest

Read `okteto.yaml` or `okteto.yml` in the root of the repo. The names of the images, services, and tests come from it, never from memory:

- `build`: the images.
- `deploy`: how the application is deployed.
- `test`: the tests, their `profiles`, and the comment above each one, which says **when to run it**.
- `dev`: the services that can be developed with `okteto up`.

If the repo has no manifest, use the `okteto-setup` skill.

## Step 2: See if the developer has `okteto up` running

It changes how you work, so look before the first deploy:

```bash
find ~/.okteto -maxdepth 3 -name okteto.pid -exec sh -c 'kill -0 "$(cat "$1")" 2>/dev/null && echo "$1"' _ {} \;
```

Each line, `~/.okteto/<namespace>/<service>/okteto.pid`, is an active session. It counts if the service is in the `dev` section of this repo.

**If there is one, only edit the code.** The files synchronize with the container, and the application reloads. Don't build, deploy, or create a Namespace: a deploy interrupts the session of the developer. Then:

- Check the result in the endpoint of that Namespace, or with `kubectl logs deploy/<service> -n <ns> --tail 100`.
- Run a command in the container with `okteto exec -n <ns> <service> -- <command>`, such as one test.
- A change in the Dockerfile, the dependencies, or the manifest doesn't synchronize. Tell the developer that it needs `okteto down` and a deploy, and let them decide when.

**If there is none**, continue with the loop.

## Step 3: One Namespace for the session

The start message of the session gives you its name, `<branch>-<session>`, such as `fix-login-3f9a1c`. Without that message, use the name of the branch and 6 random characters, and generate it only once: lowercase letters, numbers, and `-`, with 63 characters at most.

```bash
okteto namespace create <ns> --use=false
```

**Pass `-n <ns>` to every `okteto` and `kubectl` command**, except `okteto validate`, which only reads the file. The current Namespace is the same for the whole computer: with `okteto namespace use`, you'd change it for the developer and for other agents. If the user names another Namespace, use that one.

If it fails because of a limit of Namespaces, show the message and ask which one to use. Don't delete any.

## Step 4: The loop

```
change the code → okteto deploy → okteto test → fix → …until it passes
```

1. **Change the code**, and add or update its unit test.
2. **Deploy:**

   ```bash
   okteto deploy -n <ns> --wait --log-output plain
   ```

   It builds only the images whose code changed, so you don't need `okteto build` first. If you changed the manifest, run `okteto validate` before. The first deploy takes longer: give the command enough time, `--timeout 15m` for a large application, and don't start another one meanwhile. If you can, run it in the background, and look at `kubectl get pods -n <ns>` after a minute: a pod in `ImagePullBackOff` or `CrashLoopBackOff` doesn't fix itself, so don't wait for the timeout.
3. **Test:**

   ```bash
   okteto test -n <ns> --log-output plain
   ```

   It runs the tests **without a profile**: the ones of every iteration. They use the files of your working tree, but not a new image: after a change in the Dockerfile or in the dependencies, deploy first. If the tests don't need the application, run them before the deploy, because they're faster.
4. **If it fails, find out why before you change anything.** Read the whole error. To repeat only the case that fails, replace the command of that test:

   ```bash
   okteto test <test> -n <ns> --log-output plain -- <command for one case>
   ```

   For example, `okteto test unit -n <ns> -- go test -run TestLogin ./auth/...`. It takes seconds, and it uses the same image and caches. For a line with `&&`, pipes, or variables, use `--command "<line>"` instead of `--`, which runs one program with its arguments. When it passes, **run the complete `okteto test` again**: the short command isn't the proof.
5. **When the change is done, run the other tests** at the moment that their comment says, with `okteto test --profile <name>`. The end-to-end tests usually go before opening the pull request.
6. **Look at the application:** open an endpoint of `okteto endpoints -n <ns>`, and check what you changed, not only that it answers `200`.

After three attempts with the same error, stop and explain what you know. If a pod doesn't start, the deploy hangs, or something fails and the code isn't the reason, use the `okteto-troubleshoot` skill.

A test that also fails without your change isn't part of your task. Prove it, tell the user, and continue. Never delete, skip, or weaken a test to make it pass.

## Step 5: Report

- What changed, in one or two sentences.
- **Tests:** each one that ran, with its result, and the ones that didn't run, with the reason.
- **Endpoints**, from `okteto endpoints -n <ns>`.
- **Namespace:** `<okteto URL>/spaces/<ns>`. `okteto context show` has the URL.
- **The upgrade of the Okteto CLI**, if [the first command](#start-here) suggested it.

Then ask whether to delete the Namespace. If the answer is yes:

```bash
okteto namespace delete <ns>
```

It also runs the `destroy` commands of the manifest, as they are in the main branch of the repo. If your branch changes them, run `okteto destroy -n <ns>` first. Never delete a Namespace that this session didn't create.

## `okteto up`

`okteto up <service>` replaces a service with a container that synchronizes the files, reloads the application, and accepts a debugger. It's for people: you don't need it, because the loop above builds and deploys what you change.

- If the user wants hot reload, a debugger, or a shell, give them the command for **their** terminal: `okteto up <service> -n <ns>`.
- It's interactive, so in your shell it usually hangs. Run it only if the user asks you to, when nobody else has a session on that service: in the background, with `--log-output plain`, and with a `.stignore` in the folder, because without it the CLI asks for it and waits. End always with `okteto down <service> -n <ns>`.

## Share a branch

A [Preview Environment](https://www.okteto.com/docs/previews/) deploys a branch that is pushed, for other people to open it. For your own work, use the Namespace of the session. If the CI of the repo already deploys one for each pull request, open the pull request and let the CI do it. To deploy one by hand, follow [`references/previews.md`](references/previews.md).

## Feedback

If **this skill** or Okteto made you fail, such as an instruction that doesn't work as it's written, or something that the user had to correct, offer to tell the Okteto team. Do it once, after the task, and never for a mistake in the code of the user.

1. Write a few lines: the name of this skill, `okteto`, what it or the command says, what happened, and what worked. Leave out code, secrets, URLs, and the names of the company, the repo, the services, and the Namespaces.
2. Show the exact text, and ask if you can send it. Say also that they can send any other feedback themselves with `okteto feedback "<text>"`. An answer to another question isn't a yes.
3. Only after a yes, send it in single quotes, so the shell doesn't run or change anything in the text. For that, write the text without apostrophes:

```bash
okteto feedback '<the text>'
```

If nobody can answer, don't send it: put the text in the report. If the command fails, don't try again: give the user the text and the link to [open an issue](https://github.com/okteto/okteto-agent-skills/issues), which is public.

## Without anybody to answer

In CI, or in a session started from a ticket, follow the same loop. Work in a branch, run also the tests of the profiles, and open a pull request with the report if the task asks for it. Leave the Namespace, so people can see the result, and write in the report the command that deletes it. Delete it only if the task or the rules of the repo say so.

## Commands

| Command | For |
|---|---|
| `okteto deploy -n <ns> --wait` | Build what changed, and deploy |
| `okteto test -n <ns>` | The tests of every iteration |
| `okteto test -n <ns> --profile <name>` | Also the tests of that profile. It can't be combined with the name of a test |
| `okteto test <test> -n <ns> -- <command>` | One test with another command, to repeat one case |
| `kubectl logs deploy/<service> -n <ns> --since 5m` | Logs of the application. `okteto logs` never ends, because it always follows them: it's for the terminal of the developer |
| `okteto endpoints -n <ns>` | URLs |
| `okteto build <image> -n <ns> --progress plain` | Only one image, to see the complete output of a build that fails |
| `okteto validate` | Syntax of the manifest |
| `okteto context show` | The Okteto instance, and the current Namespace |
| `okteto exec -n <ns> <service> -- <command>` | A command in the container of `okteto up`. Without a session, it fails |

`kubectl get`, `describe`, `logs`, and `events` are fine to look, always with `-n <ns>`. Profiles and commands after `--` need the Okteto CLI 3.26 or later.

## Common mistakes

- **Running the tests on the laptop**, and calling it done. They run with other versions and without the services of the application.
- **Forgetting `-n`.** The command goes to the current Namespace of the developer.
- **Deploying while the developer has `okteto up` running.**
- **Using `localhost`, or only the name of a service, in a test.** The tests run in the cluster, but in another Namespace: use `http://api.${OKTETO_NAMESPACE}:8080`.
- **`okteto destroy` to fix a deploy that fails.** Deploy again: it updates what is there.
