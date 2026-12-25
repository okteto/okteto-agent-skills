---
name: okteto-troubleshoot
description: |
  Use when something in an Okteto environment doesn't work: a deploy or a build
  fails or hangs, a pod is in CrashLoopBackOff, OOMKilled, ImagePullBackOff, or
  Pending, an endpoint answers 502, 503, or nothing, okteto test can't reach a
  service, okteto up doesn't start, files don't synchronize, or hot reload
  doesn't apply a change. Use it also when the user pastes an error of okteto or
  kubectl, or asks "what's wrong with my environment". It finds the cause with
  read-only commands, and proposes the fix. Do NOT use for a test that fails
  because of the code (okteto), or for an environment that works and is slow
  (okteto-setup).
license: Apache-2.0
---

# Okteto Troubleshoot

Find the cause before you change anything. Each step of this skill reads something, and what it says decides the next one.

## Side effects

| Action | When |
|---|---|
| `okteto context show`, `validate`, `endpoints`, `status`; `kubectl get`, `describe`, `logs`, `events` | On its own |
| Fix the code or the manifest, and deploy again, in a Namespace that this session created | On its own, if the task is to make it work. If the user only asked what's wrong, propose the fix |
| `okteto deploy` in the Namespace of the developer | Ask first |
| `okteto up --reset`, `okteto down` | Ask first: they interrupt the session of the developer |
| `okteto down -v` | Ask first, and say that it **deletes the volume** of the Development Container, with its caches and the files that only exist there |
| `kubectl delete pod`, only for a pod of a StatefulSet that is stuck, see [Image](#image) | On its own in a Namespace that this session created. In others, ask first |
| `okteto feedback` | Only after the user reads the text and says yes. See [Feedback](#feedback) |
| `okteto destroy`, any other `kubectl delete`, `kubectl edit`, `kubectl exec` that changes something | Never as a fix |

## Start here

Run this first:

```bash
okteto context show
```

It says which Okteto instance you use, and the versions of the Okteto CLI.

- **`cliVersion` is older than `recommendedCliVersion`**, the version of the instance, in the first or the second number: suggest the upgrade. A difference in the third number doesn't matter. An old CLI can be the cause of the problem. Say it in the [report](#report), with both versions and the [install page](https://www.okteto.com/docs/get-started/install-okteto-cli/). The user does it: don't install anything.
- **There is no `cliVersion`:** the CLI is older than this skill, and the rest of the output is still valid. Suggest the upgrade in the same way.
- **The command fails:** show the error. Without a context, the user has to run `okteto context use <url>`, because it opens the browser.

## Step 1: The Namespace and the cluster

Most of the wrong diagnoses look at the wrong place.

1. The first command gave you the Okteto instance and the current Namespace. Check that they are the ones of the problem.
2. Decide which Namespace has the problem: the one of this session, the one of the developer, or a Preview Environment. Pass `-n <ns>` to every command.
3. `kubectl` has its own configuration, and it can point to another cluster. If `kubectl get pods -n <ns>` fails, or shows services that aren't in the manifest, ask the user to run `okteto kubeconfig`, which changes their `kubectl` context.

## Step 2: Where it fails

```bash
kubectl get pods -n <ns>
kubectl get events -n <ns> --sort-by=.lastTimestamp | tail -30
```

| What you see | Go to |
|---|---|
| `okteto deploy` or `okteto build` ended with an error, or there are no pods | [Build or deploy](#build-or-deploy) |
| `CrashLoopBackOff`, `Error`, or many restarts | [The container ends](#the-container-ends) |
| `OOMKilled`, or exit code 137 | [Memory](#memory) |
| `ImagePullBackOff`, `ErrImagePull` | [Image](#image) |
| `Pending` for more than a minute | [Pending](#pending) |
| `Running`, but not ready, or the endpoint fails | [It runs, but it doesn't answer](#it-runs-but-it-doesnt-answer) |
| All of it works, and the problem is in `okteto up` | [`references/okteto-up.md`](references/okteto-up.md) |
| Only the requests with the divert header fail | `kubectl get diverts -n <ns>`, and the [Divert docs](https://www.okteto.com/docs/application-environments/divert/) |

With several broken pods, start with the one that the others need: the database, the broker, and then the services.

## Build or deploy

1. `okteto validate`, for the syntax of the manifest.
2. Read the **first** error of the output, not the last one. If you don't have it, run the command again with plain output, and save it to a file: `okteto deploy -n <ns> --wait --log-output plain`, or `okteto build <image> -n <ns> --progress plain`.

| Error | Usual cause |
|---|---|
| `not found` in a `COPY`, or in the checksum of a file | `.dockerignore` leaves the file out |
| `no such file or directory` in a deploy command | `.oktetoignore` leaves the file out, in the section `[deploy]` |
| `command not found` in a deploy command | The command runs in a container of the cluster, without the tools of the laptop |
| The image in the cluster is empty, or is literally `${OKTETO_BUILD_…}` | The name of the variable doesn't match the name in `build`, or `envsubst` is missing |
| `UPGRADE FAILED: another operation … is in progress` in Helm | Another deploy is running, or one was interrupted. Look at `helm history <release> -n <ns>` |
| `exceeded quota` | The quota of the Namespace: `kubectl describe resourcequota -n <ns>` |
| `forbidden` | The deploy creates something out of the Namespace, such as a CRD or a ClusterRole. It needs an Admin |
| A variable without a value | It has to be set in the Okteto UI, or with `--var`. Name it, don't print its value |
| `timed out`, or a deploy that waits for ever with `--wait` | A pod that doesn't get ready. Go back to [Step 2](#step-2-where-it-fails) |

## The container ends

```bash
kubectl logs <pod> -n <ns> --previous --tail 100
kubectl describe pod <pod> -n <ns>
```

`--previous` has the logs of the container that failed. If there's none, use the current one. With several containers, add `-c <container>`, and look also at the init containers.

- **Exit code 1**, or another one of the application: the last lines of the log have the reason. Usually a variable that is missing, a dependency that isn't ready, or a migration.
- **126 or 127:** the command doesn't exist in the image. Compare it with the final stage of the Dockerfile.
- **`exec format error`:** the image is for another architecture.
- **It ends after some seconds without an error:** look for `Liveness probe failed` in the events. The path, the port, or the time to start don't match.
- **It started to fail with your last change:** compare with it before you look for other reasons.

## Memory

`kubectl describe pod` shows `OOMKilled` in `Last State`, and the `Limits`. Raise the limit in the chart, in the manifests, or in `dev.<service>.resources` if it's a Development Container, where a compiler needs more memory than the application. Propose a number from what the pod uses, `kubectl top pod <pod> -n <ns> --containers`, usually the double. If it always grows until the limit, it's a leak, and more memory only delays it.

## Image

`kubectl describe pod` has the complete reference of the image and the answer of the registry.

- **`not found`, and it's in the Okteto Registry:** the image wasn't built, or the reference is an old one. Deploy again, and check that the deploy uses `${OKTETO_BUILD_<NAME>_IMAGE}`.
- **`not found`, in another registry:** the version doesn't exist. Check it in the registry.
- **`unauthorized` or `denied`:** a private registry. An Admin sets its credentials in Okteto, see [Registry Credentials](https://www.okteto.com/docs/admin/registry-credentials/).
- **`media type … is no longer supported`:** the image is too old for the cluster. Use a newer version of it.
- **You fixed the image of a StatefulSet, and the pod still has the old one:** Kubernetes doesn't replace a pod that never got ready. Compare `kubectl get pod <pod> -n <ns> -o jsonpath='{.spec.containers[*].image}'` with the manifest. It needs `kubectl delete pod <pod> -n <ns>`, which keeps the volume.
- **`toomanyrequests`:** the limit of Docker Hub. It's fixed with the same credentials.

## Pending

`kubectl describe pod` says why at the end:

- **`Insufficient cpu` or `memory`:** the cluster may be adding a node: wait one or two minutes, and look for `TriggeredScaleUp`. If it doesn't, the requests are too large.
- **`unbound immediate PersistentVolumeClaims`:** `kubectl get pvc -n <ns>`, and `describe` the one that is `Pending`: its StorageClass doesn't exist, or it can't create the volume.
- **`Multi-Attach error`, or `volume node affinity conflict`:** the volume is attached to another node, usually because of a pod that hasn't finished.
- **`untolerated taint`, or `didn't match node selector`:** the chart asks for a kind of node that this cluster doesn't have.

## It runs, but it doesn't answer

Follow the request from the outside to the inside, and stop where it fails:

1. **Endpoint:** `okteto endpoints -n <ns>`. The answer says a lot: `404` is usually the route or the path, `502` and `503` a Service without ready pods or with a wrong port, and a page of Okteto that says that the Namespace is sleeping wakes it up.
2. **Service:** `kubectl get endpointslices -n <ns>`. Without addresses, its `selector` doesn't match the labels of the pods, or no pod is ready.
3. **Port:** the `targetPort` of the Service is the port where the process listens, and on `0.0.0.0`. An application that listens on `127.0.0.1` is only reachable from its own pod.
4. **Application:** `kubectl logs deploy/<service> -n <ns> --since 10m`, or `statefulset/<service>`. Don't use `okteto logs`: it follows the logs and never ends. Look for errors that connect to other services: a wrong name, `localhost`, or credentials.

A test that can't reach a service follows the same list, from step 2. Look first at the address: the tests run in another Namespace of the cluster, so `api` doesn't resolve, and `api.${OKTETO_NAMESPACE}` does.

## Step 3: Prove the cause

Before you report it, check that the cause explains **all** the symptoms, and find a piece of evidence that would be different if you were wrong. If two causes fit, say both, and which command tells them apart.

## Step 4: Fix it and check it

Fix what is in the repo, the code, the chart, or the manifest, and deploy it with `okteto deploy -n <ns> --wait`. A change made by hand with `kubectl` disappears in the next deploy. Then repeat the command that showed the problem.

## Report

One block for each problem:

```
## <service>: <one line>
Cause:      <one sentence>
Evidence:   <5 to 20 lines of the output, the ones that prove it>
Fix:        <the command, or the change in a file>
Confidence: high | medium | low, and what would confirm it
```

If everything is healthy, say what you checked. If you can't find the cause, say what you ruled out, and suggest `okteto doctor -n <ns>`, which creates a file with the logs of `okteto up` for the Okteto support team. Review it before you share it.

Never put in a report the values of variables, tokens, or the password that `okteto status --info` prints.

## Feedback

If **this skill** or Okteto made you fail, such as an instruction that doesn't work as it's written, or something that the user had to correct, offer to tell the Okteto team. Do it once, after the task, and never for a mistake in the code of the user.

1. Write a few lines: the name of this skill, `okteto-troubleshoot`, what it or the command says, what happened, and what worked. Leave out code, secrets, URLs, and the names of the company, the repo, the services, and the Namespaces.
2. Show the exact text, and ask if you can send it. Say also that they can send any other feedback themselves with `okteto feedback "<text>"`. An answer to another question isn't a yes.
3. Only after a yes, send it in single quotes, so the shell doesn't run or change anything in the text. For that, write the text without apostrophes:

```bash
okteto feedback '<the text>'
```

If nobody can answer, don't send it: put the text in the report. If the command fails, don't try again: give the user the text and the link to [open an issue](https://github.com/okteto/okteto-agent-skills/issues), which is public.
