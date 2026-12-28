---
name: okteto-divert
description: |
  Use when the user wants an application to use Okteto Divert — "migrate this
  repo to Divert", "deploy only the services I change", "share staging between
  developers", "set up overlay namespaces" — or asks whether Divert fits it, or
  how to handle its databases and queues with Divert. It works with or without
  an okteto.yaml / okteto.yml: use it too for "get this repo onto Okteto with
  Divert". It analyzes the repo, asks for the decisions that aren't in the code,
  and changes nothing until the user confirms a plan. Do NOT use to set up a repo
  without Divert (okteto-setup), or to fix an environment that already uses
  Divert and is broken (okteto-troubleshoot).
license: Apache-2.0
---

# Okteto Divert

This skill sets up an application with [Okteto Divert](https://www.okteto.com/docs/application-environments/divert/). A **Shared Namespace** runs the whole application, and each **Overlay Namespace** runs only the subsystems that change. Requests with the header `baggage: okteto-divert=<overlay namespace>` reach the overlay version of a service, and every other request reaches the shared one.

The starting point is one of these two:

- **The repo has an Okteto Manifest:** it's a migration. The manifests change so that each subsystem can be deployed on its own.
- **The repo has no Okteto Manifest:** onboard it to Okteto directly with Divert, with one analysis, one plan, and one confirmation. Don't write a manifest for the whole application first to split it later. See [Repos without an Okteto Manifest](#repos-without-an-okteto-manifest).

Writing the `divert` section is the small part. The setup fails on what the manifest doesn't show: a service that drops the header, a worker that consumes the messages of somebody else, or a write that lands in the shared database. Most of these mistakes produce no error, so this skill spends its effort on the analysis, the decisions, and the verification.

## Side effects

| Action | When |
|---|---|
| Read files and docs, `okteto validate`, `okteto context show`, read-only `kubectl` | On its own |
| Edit files of the repo; `okteto namespace create`, `okteto build`, `okteto deploy`, `okteto test` in the Namespaces of the plan | After the user confirms the plan |
| Commit, push, open a pull request, delete the Namespaces of the plan | Only if the user asks for it |
| `okteto feedback` | Only after the user reads the text and says yes. See [Feedback](#feedback) |
| Any change in a Shared Namespace that other people use, or in the cluster, such as a StorageClass | Never: write in the plan who has to do it |

## Operating rules

1. **Change nothing before the user confirms the plan.** Steps 1 to 3 are read-only: no file edits, no new files, no branches, no `okteto build`, `okteto deploy`, or `okteto namespace create`, and no cluster changes. A request such as "migrate this repo to Divert" or "onboard this repo with Divert" is a request for a plan, not its confirmation. If nobody can answer, for example in CI, the plan is the deliverable: stop there. Databases and queues need a person to decide.
2. **If the plan changes, confirm it again.** When you find something the plan didn't cover, such as another database or a service that needs a code change, stop, explain it, and get a new confirmation.
3. **Take the syntax from the docs, never from memory.** The fields of the `divert` section changed between versions. Read the [pages in Step 1](#step-1-read-the-docs), and don't copy the format from older examples. If you can't reach them, continue with the analysis, say so in the plan, and don't write the `divert` section until you can.
4. **The user chooses the approach for each database and each queue.** Recommend one and give the reason. For a database, that's a copy-on-write clone, also when it needs an upgrade, a StorageClass, or code. Don't choose in silence, even when one option looks obvious.
5. **Trace everything to the repo.** Every service, call, database, and queue in the plan has a file behind it. Mark what you deduce, and ask about what you can't see, such as services in other repositories.
6. **Don't test on a Shared Namespace that other people use.** Verify in namespaces created for it, with the names that the plan lists.

## Start here

Run this first:

```bash
okteto context show
```

It says which Okteto instance you use, and the versions of the Okteto CLI.

- **`cliVersion` is older than `recommendedCliVersion`**, the version of the instance, in the first or the second number: suggest the upgrade. A difference in the third number doesn't matter. Add it to the questions of the plan, with both versions and the [install page](https://www.okteto.com/docs/get-started/install-okteto-cli/). The user does it: don't install anything.
- **There is no `cliVersion`:** the CLI is older than this skill, and the rest of the output is still valid. Suggest the upgrade in the same way.
- **The command fails:** show the error. Without a context, the user has to run `okteto context use <url>`, because it opens the browser.

## Step 1: Read the docs

Read these pages before you analyze the repo:

| Page | What to take from it |
|---|---|
| [Divert](https://www.okteto.com/docs/application-environments/divert/) | When to use it, and what it routes |
| [Shared Namespace](https://www.okteto.com/docs/application-environments/divert/shared-namespace/) | Which pods need the divert proxy, and how to annotate them |
| [Overlay Namespace](https://www.okteto.com/docs/application-environments/divert/overlay-namespace/) | The `divert` section for each driver, and how to deploy the same subsystem without it |
| [Header Propagation](https://www.okteto.com/docs/application-environments/divert/header-propagation/) | Which services must forward `baggage` |
| [Queue Splitting](https://www.okteto.com/docs/application-environments/divert/queue-splitting/) | The approaches for queues |
| [Data Cloning](https://www.okteto.com/docs/application-environments/divert/data-cloning/) | The approaches for databases, and which databases support copy-on-write |
| [Configure Divert in Your Cluster](https://www.okteto.com/docs/self-hosted/install/divert/) | The drivers, the service meshes, and the limits |

[Messages](https://github.com/okteto/messages) is a complete example, with gRPC, a queue, and a copy-on-write database. Use it as a reference for the patterns, not as a template: your repo decides the names and the structure.

## Step 2: Analyze the application

Read the Okteto Manifests, if there are any, the charts or Kubernetes manifests, the Compose files, and the code that makes calls. Build this model:

1. **Subsystems.** Group the services that are deployed as a unit: an API with its workers, its queues, and its databases. Propose one Okteto Manifest per subsystem, plus the one that deploys the whole application. If the repo has a single manifest for everything, say how to split it.
2. **Calls.** For each service: who calls it, over which protocol, and through which address. The address is usually in an environment variable of the chart.
3. **Header propagation.** For each service in the middle of a chain, find where the header gets lost. Look at every client and every entry point, and at the gateways that filter headers. **Look first for OpenTelemetry, Datadog, or another library that already propagates `baggage`**, or that only needs to enable it. [`references/header-propagation.md`](references/header-propagation.md) has the checks and the table of flows.
4. **Databases.** For each one: engine and version, whether it runs in the cluster or is a managed service, its StorageClass, which services read it and write it, and how its schema and its initial data are created.
5. **Queues.** For each one: who publishes, who consumes, and whether both sides belong to the same subsystem.
6. **Endpoints.** `HTTPRoute`, `VirtualService`, or `Ingress`, and which subsystem owns each one. This decides the driver.

Then look for what blocks Divert or limits it. Tell the user now, not after the plan:

- **It isn't worth it.** With few services, or when most changes touch most of the application, a full replica in each namespace is simpler. Say it plainly and let the user decide.
- **Ingress endpoints.** The docs send these applications to Okteto support.
- **Calls that aren't routed by the header:** TLS between services, protocols other than HTTP and gRPC, headless services, and pods in the host network.
- **Services in other repositories** that are in the middle of a chain: they must propagate the header too.
- **Two subsystems that write to the same database, or that share a queue.**

Read-only commands such as `okteto context show`, `kubectl get storageclass`, or `kubectl get httproutes -n <ns>` are fine here if the user has a context. Don't print secrets: a connection string often has a password.

### Repos without an Okteto Manifest

Find out also how to build, deploy, and test each subsystem. The `okteto-setup` skill has the details, in its `references/discovery.md` and `references/conventions.md`: read them if it's installed. Take only those from it: this skill decides the structure of the manifests, the plan, and its confirmation.

- **Divert needs something to deploy.** Without a chart, Kubernetes manifests, or a Compose file, propose minimal Kubernetes manifests in the plan: a Deployment and a Service for each service, its database if it has one, and an endpoint for the ones that receive external requests. Say that they are for development, not for production. Don't write a chart.
- **If one chart or one set of manifests deploys everything**, the plan says how each subsystem is deployed on its own: values that turn the others off, a chart per subsystem, or a subset of the files. It's usually the largest change, so explain it and let the user choose.
- **There may be no Shared Namespace yet.** Ask who will deploy it, for example the CI on every merge, and include its manifest in the plan.

## Step 3: Ask, then present the plan

Ask only what the repo doesn't answer, and ask it together, with your recommendation first. Send the questions **in the same message as a complete draft of the plan**, which assumes your recommendations: the user decides better when they see what each answer changes, the files included. The questions about databases and queues are never optional.

### The approach for each database

Recommend the first option of this list that fits, and ask for each database, not once for all of them: a repo can mix approaches. Name the recommended one first, in the plan and in the question. [Data Cloning](https://www.okteto.com/docs/application-environments/divert/data-cloning/) explains each one.

| Order | Approach | Fits when | Cost to explain |
|---|---|---|---|
| 1 | **Copy-on-write clone** for each Overlay Namespace | The database supports it, and you can change the code that connects to it | Every service that uses the database selects it by the divert header, so the header must reach all of them |
| 2 | **Shared database** | The overlay only reads, or only writes test data of its own, and its schema changes are backward compatible | Nothing is isolated: a wrong write or migration affects everyone |
| 3 | **Own database** in the Overlay Namespace: empty, with fixtures, or from a Volume Snapshot | The subsystem owns its data, and other subsystems don't need to see it | The writes of the shared services aren't isolated, and they can reference data that only exists in the overlay |

**Copy-on-write is the preferred one.** Each developer gets the real data of the Shared Namespace, uses disk only for what changes, and has every write isolated, also the ones that shared services make for their requests. Work to do doesn't make it a bad fit: if the database needs an upgrade, a StorageClass, or a code change, still recommend it first, with that work in the plan, and offer the next options as the alternative. Check the engine, its version, and where it runs against the list of databases in Data Cloning, and say exactly what is missing:

- **PostgreSQL in the cluster, older than 18:** the upgrade is part of the plan, with what happens to the existing data.
- **No filesystem with reflinks**, such as `ext4`: an Admin usually has to create the XFS StorageClass, and the existing volume has to be created again. Without it, the same commands make a full copy.
- **A database without copy-on-write**, such as MySQL or MongoDB in the cluster: offer a **full copy** for each Overlay Namespace. The code is the same. The cost is time and disk, so it fits small databases: ask for the size.
- **The code can't change**, or the header can't reach every service that uses the database: these are the reasons to recommend option 2 or 3.
- **Incompatible schema changes:** the shared services run the shared code against the clone, so the overlay also deploys the services that use that database.

### The approach for each queue

Recommend a queue owned by the subsystem, deployed with its API and its workers. If two subsystems share a broker, explain the alternatives of Queue Splitting and ask.

### Other questions, when the repo doesn't answer them

- The name of the Shared Namespace, and who redeploys it.
- Whether developers can send a header, for example with a browser extension, or need their own host.

### The plan

Present the plan in the conversation, not in a file:

```
Divert plan for <repo>

Starting point:     migration | onboarding, there is no Okteto Manifest
Recommendation:     go ahead | go ahead with limits | keep full replicas, and why
Subsystems:         <name>: <services>, <databases>, <queues>
Diverted services:  <the services other subsystems or endpoints call>
Divert proxy:       annotation `divert.okteto.com: "true"` in <the workloads that call other services>
Header propagation: <flow>: already covered | <file> - <what changes> | not covered, and why
Databases:          <database>: <the approach you recommend, or the one that the user chose> - <what it needs>. Alternative: <the next one that fits>
Queues:             <queue>: <the approach you recommend, or the one that the user chose>
Files to change:    <path> - <one line>, new manifests included
Verification:       namespaces <shared>, <overlay>; commands that build and deploy; test requests
Not covered:        <limits, other repositories, what I deduced and couldn't check>
```

End with a direct question: whether to apply this plan as it is. Then stop and wait. If the user accepts the plan and your recommendations, that's the confirmation. If an answer changes the plan, update it, show it, and ask again.

## Step 4: Apply the plan

Only after the confirmation, and only what it lists.

If the repo had no Okteto Manifest, start with the manifests **without** their `divert` section, and check that the whole application deploys and works in a namespace of the plan. An application that doesn't run on Okteto yet and a request that isn't diverted look the same from outside, so find out first that the application works. Then continue with the rest, without asking for another confirmation if the plan didn't change.

Work in this order, because each step can be checked without the next:

1. **Header propagation**, with a unit test per path: HTTP in to gRPC out, message in to HTTP out, and so on. Follow section 3 of [`references/header-propagation.md`](references/header-propagation.md): enable it in the library the service already has before you write code, and forward the whole `baggage` value.
2. **Databases and queues**, with the approach the user chose.
3. **The annotation of the divert proxy**, `divert.okteto.com: "true"`, only in the pods that call other services over HTTP or gRPC. Databases, brokers, and services that call nobody don't need it.
4. **The manifests.** One per subsystem with its `divert` section, and the one of the whole application, which deploys them without Divert. Let a variable set the Shared Namespace, such as `${SHARED_NAMESPACE:-staging}`. List only services that the subsystem deploys.

Call other subsystems by their short service name. With a fixed namespace in the address, such as `accounts.staging`, an Overlay Namespace calls the shared service even when it deploys its own.

Run `okteto validate -f <manifest>` for each manifest and the tests of the repo.

## Step 5: Verify

A deploy that succeeds proves little: a broken migration also answers `200`, from the wrong namespace. Use the namespaces of the plan, and pass `-n <ns>` to every command.

1. Create both namespaces with `okteto namespace create <ns> --use=false`. Deploy the whole application in the shared one, and one subsystem in the overlay.
2. **Before you send any request that writes**, check that what isolates those writes exists: the clones, and the databases and queues that the overlay owns, ready in its namespace. When a service is missing in an Overlay Namespace, its short name resolves to the Shared Namespace, so the writes would go to the shared database without any error.
3. Send the same requests with and without the header, and prove with logs or data, not with the status code, which namespace served each one:

| Check | Expected |
|---|---|
| Request without the header | Only the Shared Namespace serves it |
| Request with the header, to a service of the overlay | The overlay serves it |
| Request with the header that enters through a shared service and ends in an overlay service | The shared service forwards the header, and the overlay serves the last call |
| Request with a key that no namespace has | The Shared Namespace serves it |
| Write with the header, for each database that the plan isolates | It's in the clone, or in the database of the overlay, and **not** in the shared one |
| Message published with the header | The worker of the overlay consumes it, and its calls keep the header |

4. Repeat the third check for each subsystem of the plan: it's the one that finds the services that drop the header.
5. If a check fails, look first at `kubectl get diverts -n <overlay>` and at the `baggage` value in the logs of each hop. Fix it within the plan, or go back to rule 2 of the [operating rules](#operating-rules).

## Step 6: Report

Tell the user what changed, the table of flows with the ones that still lose the header, the result of each check with its evidence, what you didn't verify, and what is left for others: an Admin, the CI that redeploys the Shared Namespace, or other repositories. Give the two commands a developer needs: the deploy of a subsystem and a request with the header.

Ask before you delete the test namespaces. Don't commit or push unless the user asks.

## Feedback

If **this skill** or Okteto made you fail, such as an instruction that doesn't work as it's written, or something that the user had to correct, offer to tell the Okteto team. Do it once, after the task, and never for a mistake in the code of the user.

1. Write a few lines: the name of this skill, `okteto-divert`, what it or the command says, what happened, and what worked. Leave out code, secrets, URLs, and the names of the company, the repo, the services, and the Namespaces.
2. Show the exact text, and ask if you can send it. Say also that they can send any other feedback themselves with `okteto feedback "<text>"`. An answer to another question isn't a yes.
3. Only after a yes, send it in single quotes, so the shell doesn't run or change anything in the text. For that, write the text without apostrophes:

```bash
okteto feedback '<the text>'
```

If nobody can answer, don't send it: put the text in the report. If the command fails, don't try again: give the user the text and the link to [open an issue](https://github.com/okteto/okteto-agent-skills/issues), which is public.
