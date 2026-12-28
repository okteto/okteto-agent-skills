# Discovery

What to read in a repo, and how to turn it into the plan. Everything here is read-only.

## Signals

Look at all of them: they complement each other. Skip `node_modules`, `vendor`, and build folders.

| Signal | What it gives |
|---|---|
| CI workflows, `Makefile`, `README` | The commands that the team really uses to build, deploy, and test |
| `**/docker-compose*.y*ml`, `**/compose*.y*ml` | Services, ports, variables, order, and a deploy source |
| `**/Chart.yaml` | A deploy source. Read `values.yaml` to find where the image of each service goes |
| Files with `kind:` in `k8s/`, `manifests/`, `deploy/`, outside `templates/` | A deploy source |
| `**/Dockerfile*` | Images, versions, `WORKDIR`, start command. One in a folder is usually one service |
| `package.json`, `go.mod`, `pom.xml`, `build.gradle*`, `pyproject.toml`, `requirements.txt`, `Gemfile`, `composer.json`, `Cargo.toml`, `*.csproj` | Language, version, commands, and test frameworks |
| `okteto.y*ml`, `.dockerignore`, `.oktetoignore`, `.stignore` | What Okteto has now |

- **Follow the Compose files.** Resolve `include`, `extends`, anchors, and `x-` fields before you list the services. With several files, the one with `build:` describes development, and the one with only published images describes a deploy.
- **A Compose file with Okteto extensions**, such as `endpoints` or `public`, was written to be deployed with Okteto: prefer it.
- **A service with a published image and no source in the repo** is infrastructure. Deploy it, and leave it out of `build` and `dev`.
- **`sleep infinity` or `tail -f /dev/null`** as a command isn't how the application starts: it keeps a container alive for development. Find the real command in the Dockerfile or in the README.
- **A single service without a Dockerfile** takes its name from the project: `name` in `package.json` or in `pyproject.toml`, or the folder of the repo.

## The version of each language

Use the version that the repo declares, in this order: the Dockerfile that goes to production, the version file, and the language manifest.

| Language | Where it's declared |
|---|---|
| Go | `go` and `toolchain` in `go.mod` |
| Node.js | `.nvmrc`, `.node-version`, `engines.node` |
| Python | `.python-version`, `requires-python` |
| Java | `maven.compiler.release`, `java.version`, `sourceCompatibility`, the toolchain of Gradle |
| Ruby | `.ruby-version`, `ruby` in the `Gemfile` |
| PHP | `require.php` in `composer.json` |
| Rust | `rust-toolchain.toml`, `rust-version` |
| .NET | `global.json`, `TargetFramework` |

If nothing declares it, ask in the plan. Without anybody to answer, use the current stable version, and list it as a decision to review.

## The deploy source

| The repo has | Then |
|---|---|
| One source | Use it |
| A chart or manifests, and a Compose file | Ask. Look first at which one the CI and the README use |
| Several charts or folders of manifests | Ask which one is the good one, and whether some are only for production |
| Values or overlays for development | Use them: they usually have smaller resources and no cloud services |
| None | Propose a minimal `k8s.yml`, see [conventions](conventions.md#deploy). Don't write a chart |
| It's deployed from another repo | Ask for that repo: the manifest can list it in `dependencies` |

Look also for what the deploy needs and the repo doesn't have: secrets, a private registry, a cloud database, or CRDs that an Admin installs. Put them in the plan now, so the deploy doesn't fail on them later.

## The tests

Find every kind of test, and what each one needs:

| It needs | Usually | In Okteto |
|---|---|---|
| Only the code | Lint, unit | No profile |
| A database or a broker | Integration | A profile, and the services that `okteto deploy` creates, reached as `<service>.${OKTETO_NAMESPACE}` |
| Docker in the machine, such as Testcontainers | Integration | Point the tests to the deployed services. If they can't change, ask before you plan more |
| The application running | End to end | A profile, and the endpoint as a variable |

Use the commands of the CI: they're the ones known to pass. Note the reports that they write, such as JUnit or coverage: they go to `artifacts`.
