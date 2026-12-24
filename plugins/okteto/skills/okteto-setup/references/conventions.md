# Conventions

How to write each section of the Okteto Manifest and the ignore files. The language guides, such as [Okteto with Go](https://www.okteto.com/docs/application-environments/develop/golang/), have complete examples, and the [Okteto Manifest reference](https://www.okteto.com/docs/reference/okteto-manifest/) has every field. Check what you write with `okteto validate`: it knows the schema, so don't look for it on the disk.

| Section | Its fields |
|---|---|
| `build.<image>` | `args`, `context`, `depends_on`, `dockerfile`, `image`, `secrets`, `target` |
| `deploy` | A list of commands, or `commands`, `compose`, `context`, `divert`, `endpoints`, `image`, `remote` |
| `destroy` | A list of commands, or `commands`, `context`, `image`, `remote` |
| `test.<test>` | `artifacts`, `caches`, `commands`, `context`, `depends_on`, `hosts`, `image`, `profiles`, `skipIfNoFileChanges` |
| `dev.<service>`, the usual ones | `command`, `container`, `environment`, `envFiles`, `forward`, `image`, `initContainer`, `persistentVolume`, `probes`, `resources`, `reverse`, `secrets`, `securityContext`, `selector`, `services`, `sync`, `volumes`, `workdir` |

The other sections are `name`, `icon`, `dependencies`, and `external`.

The examples are a starting point. When a repo already does something in another way that works, keep it.

## A complete example

One service, `api`, written in Go and deployed with Kubernetes manifests:

```yaml
build:
  dev:
    context: .
    target: dev
  api:
    context: .
    target: prod
    depends_on:
      - dev

deploy:
  - envsubst < k8s.yml | kubectl apply -f -

test:
  # Run it in every iteration
  unit:
    image: ${OKTETO_BUILD_DEV_IMAGE}
    caches:
      - /go/pkg/mod
      - /root/.cache/go-build
    commands:
      - go test ./...
  # Run it before opening the pull request: it needs the application deployed
  e2e:
    profiles: [e2e]
    image: ${OKTETO_BUILD_DEV_IMAGE}
    caches:
      - /go/pkg/mod
      - /root/.cache/go-build
    commands:
      - go test -tags e2e ./e2e/...

dev:
  api:
    image: ${OKTETO_BUILD_DEV_IMAGE}
    command: air
    sync:
      - .:/usr/src/app
    persistentVolume:
      enabled: false
```

With several services, repeat the pattern with a `dev` image for each one, such as `api-dev`, and the folder of the service as its `context`. Leave out the sections that the user didn't choose. Write a comment only where the reason isn't obvious.

## Build

- **Two stages in one Dockerfile:** `dev`, with the compiler and the tools to test and reload, and `prod`, with only what runs. `depends_on` builds `dev` first, so `prod` reuses its layers.
- **If the repo already has a Dockerfile**, add the `dev` stage and the cache mounts to it, and show the diff. Don't change the result of the production stage. If the team doesn't want to touch it, write a `Dockerfile.dev`.
- **Official images, with a version:** `golang:<version>-trixie`, not `latest`. A moving tag pulls the image again and breaks builds without a change in the repo. For the images of the team, keep the ones they use. The same for the tools that you install, such as `air`: if no file of the repo has their version, look for the current one, and write it.
- **From what changes least to what changes most:** system packages, tools, dependencies, code.
- **Copy the dependency files before the code**, when the tool can install with only them. A change in the code then doesn't install them again.
- **Copy specific paths.** `COPY . .` is fine only with an allowlist in `.dockerignore`, because then the context has only what the build reads.
- **Cache mounts** for the downloads and for the compiler: `RUN --mount=type=cache,target=<folder>`. They aren't part of the image: copy out of them what the image needs, and mount them also in each later `RUN` that reads them. With a mount only in `go mod download`, the next `go build` doesn't find the modules. Okteto gives each mount an `id` of its own for the repo, but the CLI 3.26 and earlier miss the mounts that are in a continuation line, after a `\`: those share the cache with every other repo. Give them an `id`, such as `--mount=type=cache,id=<repo>-target,target=/usr/src/target`. It matters for folders with compiled files, not for the speed.
- **`COPY --chown`** instead of `RUN chown -R`, which writes every file again in a new layer.
- **To look inside a base image**, or to try a command, build a temporary Dockerfile, outside of the repo, with `okteto build -n <ns> -f <file> --progress plain <folder>`. Without `-t` it pushes nothing. Never add `-t` with a name of your own: a short name goes to Docker Hub.
- **No secrets in the image.** Use `secrets` in `build` and `RUN --mount=type=secret`, never `args` or `ENV`.

Each image is available to the other sections as `${OKTETO_BUILD_<NAME>_IMAGE}`, with the name in capital letters and `-` changed to `_`: `api-dev` is `${OKTETO_BUILD_API_DEV_IMAGE}`.

## Deploy

The commands run in a container of the cluster, with `kubectl`, `helm`, and `envsubst`. They don't see the tools of the laptop.

| Source | Section |
|---|---|
| Helm | `helm upgrade --install <name> <chart> --set <path>.image=${OKTETO_BUILD_API_IMAGE}`, with the values that the chart really has. If it separates repository and tag, use `_REGISTRY`, `_REPOSITORY`, and `_SHA` |
| Kubernetes manifests | `envsubst < k8s.yml \| kubectl apply -f -`, with `image: ${OKTETO_BUILD_API_IMAGE}`. If the files have other `$` that must stay, limit it: `envsubst '$OKTETO_BUILD_API_IMAGE'` |
| Compose | `deploy: { compose: compose.yaml }`. Okteto replaces the image of each service that has the same name in `build` |

- **Endpoints:** if nothing creates one, add the annotation `dev.okteto.com/auto-ingress: "true"` to the Service that receives the traffic of users.
- **No Namespace in the files.** A `namespace:` in the manifests, or `-n` in the commands of the section, deploys out of the Namespace of the user.
- **Resources for development:** small requests, and one replica.

### A minimal `k8s.yml`

Only when the repo has nothing to deploy. For each service, a Deployment and a Service with the same name, the image from the variable, the port, and a readiness probe if the application has a path for it. For a database, a StatefulSet with the official image and a volume. Say in the plan that it's for development.

### Compose files written for laptops

Look for these before you use a Compose file as the deploy source:

- **Source mounts**, such as `./api:/app`: in the cluster they're empty volumes that hide the code of the image.
- **Ports with an address**, such as `127.0.0.1:9229:9229`: Okteto rejects them.
- **Commands that keep the container alive**, such as `sleep infinity`.
- **Configuration files mounted from the host.** They have to be in an image.

Propose a copy without them, `compose.okteto.yaml`, and leave the original as it is. Say with a comment in the copy where it comes from.

## Test

- **The image is the `dev` image**, so the tests have the same tools as the build.
- **`caches`** for the folders of the package manager and of the compiler: usually the same paths as the cache mounts of the Dockerfile. Each test keeps its own ones between its runs. They start empty, so the first run is slower.
- **`artifacts`** for the reports, so they come back to the repo. Add them to `.gitignore`.
- **Profiles:** no profile for what runs in every iteration. A profile name has letters, numbers, `_`, `.`, and `-`. A test without a profile can't have in `depends_on` a test with a profile that isn't enabled.
- **Write above each test when to run it**, as in the example.
- **The exit code decides.** With a pipe, such as `npm test | tee report.txt`, use `bash -o pipefail -c`, or a failure passes as a success.
- **A test has no `environment` field**, and it doesn't get the variables of the application. Set the ones that it needs in its command, `DATABASE_URL=postgres://postgresql.${OKTETO_NAMESPACE}:5432/test npm test`, or with `ENV` in the `dev` stage. The values that are secrets come from the variables of Okteto.
- **A test that needs a database** needs the application deployed too, so it isn't a unit test: give it a profile, or say in its comment that `okteto deploy` goes first. Use another database than the one of the application if the tests delete the data.
- **The tests reach the deployed services with their Namespace:** `postgresql.${OKTETO_NAMESPACE}:5432`. Only `postgresql` doesn't resolve, because the tests run in another Namespace of the cluster, and `localhost` is the container of the test.

## Dev

- **The name** is the one of the Deployment, StatefulSet, or Compose service that it replaces.
- **`command`** starts the application with hot reload. Use `bash` only if there's no way to reload it.
- **`sync`** goes to the `WORKDIR` of the `dev` stage. In a repo with several services, sync the folder of the service, not the whole repo.
- **`persistentVolume.enabled: false`** by default: there's no volume to create or to fill up. If the first compilation takes long, enable it and put the caches of the language in `volumes`.
- **`forward`** is `local:remote`, to reach a port of the container. **`reverse`** is `remote:local`, for a debugger that connects from the container to the laptop.
- **`resources`:** a compiler needs more memory than the application. Set `requests` and `limits` when the container is killed or slow, or when the Namespace has a quota.

## Ignore files

Each one limits a different upload, and it's what helps the most.

| File | Limits | Which rule wins |
|---|---|---|
| `.dockerignore`, in the build context | `okteto build` | The last one that matches |
| `.oktetoignore`, next to the manifest | `okteto deploy`, `okteto destroy`, `okteto test` | The last one that matches |
| `.stignore`, in the synchronized folder | `okteto up` | The **first** one that matches |

`.dockerignore` and `.oktetoignore` exclude everything, and then allow what is read:

```text
# .dockerignore
*
!go.mod
!go.sum
!**/*.go
!static
```

```text
# .oktetoignore
[deploy]
*
!k8s.yml

[destroy]
*
!k8s.yml

[test]
*
!go.mod
!go.sum
!**/*.go
!static
```

- **Check the allowlist against the Dockerfile:** every `COPY` needs its files in it. A build that worked and now doesn't find a file is almost always this.
- **`[test]` needs more than the build:** the test files, their fixtures, and their configuration.
- **A folder that comes back**, such as `node_modules` inside `!packages`, needs its own exclusion at the end: `**/node_modules/**`.
- **With several Dockerfiles in one context**, each one can have its own file, such as `Dockerfile.dev.dockerignore`.

`.stignore` lists only what shouldn't travel. Without this file, `okteto up` stops to ask for it:

```text
# .stignore
.git
/node_modules
/dist
/coverage
.vscode
.idea
.DS_Store
```

Put in it the Git metadata, the dependencies that the image already has, what the application or the tests generate in the container, and the files of the IDE. A path that starts with `/` is relative to the synchronized folder.
