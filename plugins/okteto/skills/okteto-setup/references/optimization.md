# Measure and optimize

Find where the time goes, change one thing at a time, and keep only what improves. Until you measure it, a cause is only a hypothesis: say so in the plan, also when the code makes it look obvious. The best practices behind it are in [Optimize Your Application Environment](https://www.okteto.com/tutorials/optimize-your-application-environment/).

**Take the "before" numbers first**, with the files as they are. In a repo that didn't use Okteto there's no "before": the first version that works is the reference.

Work in the Namespace of the plan. Every change for a measurement, such as a comment in a file, is temporary: undo it.

## Measure

Three scenarios of the build, because each one has a different fix:

| Scenario | How | What it shows |
|---|---|---|
| **From scratch** | `okteto build --no-cache --build-arg BUILDKIT_CACHE_MOUNT_NS=<random>` | What a new project, or a new BuildKit pod, waits for |
| **A dependency changes** | Add a blank line or a comment to the dependency file, such as `requirements.txt`, then `okteto build` | Whether the cache mounts work: the step runs again, without downloading everything |
| **One line of code changes** | Change a comment in a source file, then `okteto build` | What a developer or an agent waits for in every iteration. **It's the one that matters most** |

`--no-cache` alone also empties the cache mounts that the team uses. `BUILDKIT_CACHE_MOUNT_NS` gives the measurement its own ones.

Then the rest:

| What | How |
|---|---|
| Deploy | `okteto deploy --wait` twice. The second one has the images built, so it's only the context, the commands, and the start of the pods |
| Tests | `okteto test` twice. The first run fills the `caches`, and the second one uses them |
| Pull of the images in the cluster | `kubectl get events -n <ns> --field-selector reason=Pulled`: the time and the size of each image |

Run the builds with `-n <ns> --progress plain`, save each output to a file outside the repo, and take the total time with `date +%s`. In the output:

| Line | Part |
|---|---|
| `transferring context: 9.05kB 0.1s` | Upload of the context |
| `extracting sha256:… 2.7s` | Pull of the base image |
| `#5 DONE 27.4s` | Time of a step, whose instruction is in `#5 [dev 2/5] RUN …` |
| `#5 CACHED` | The step didn't run |
| `pushing layers 3.8s` | Push of the image |

### Measurements that you can trust

- **A build or a test can land on another BuildKit pod, with nothing cached:** each pod has its own caches. You see it when a change of one line downloads the base image, or when the second run of a test downloads its dependencies again. That measurement isn't valid: run it again.
- **Smart Builds skip an image that is already built**, and the build takes a second. It says so in the output. To measure the same code twice, set `OKTETO_SMART_BUILDS_ENABLED=false`. A change only in `--build-arg` doesn't turn them off either.
- **Repeat a measurement that decides something.** Compare the same scenario before and after, never a cold build with a warm one.

## Fix the largest part first

| What you see | Change |
|---|---|
| The context is larger than the source code | An allowlist in `.dockerignore`. For the deploy and the tests, sections in `.oktetoignore` |
| A change in the README or in the tests builds the image again | The same allowlist, and specific paths in `COPY` |
| A code change installs the dependencies again | `COPY` of the dependency files, install, and then `COPY` of the code |
| A dependency change downloads everything | A cache mount on the folder of the package manager |
| A code change compiles everything | A cache mount on the cache of the compiler |
| Two images repeat the same steps | One Dockerfile with a stage for each image, and `depends_on` |
| The push or the pull takes long | A smaller final stage, without the compiler. No `RUN chown -R`. Keep the layers that change at the end, and small |
| The pull of the base image takes long | A `slim` image, and the same base in all the services |
| Tools installed in the `commands` of a test or of the deploy | Install them in the `dev` image, or use an image that has them |
| The test installs or compiles everything in each run | `caches`, with the folders of the package manager and of the compiler |
| One long test with parts that don't depend on each other | Several tests. One `okteto test` runs them one after another, so start each one in its own command, for example in parallel jobs of the CI |
| The deploy waits for a pod | Look at its events and probes: a long `initialDelaySeconds`, a pull, or a dependency that isn't ready |
| `okteto up` compiles for a long time at the start | `persistentVolume` enabled, and the caches in `volumes` |

After each change, run the scenario that it should improve, and the tests. If it doesn't improve, or it's within the noise, undo it and write it down.

Stop when there's nothing else in the table, or after two changes in a row that improve less than 10%.

## Recommend, don't apply

They change how the team works, so they need a decision of their own:

- **[Volume Snapshots](https://www.okteto.com/docs/application-environments/use-volume-snapshots/)**, when a script that loads data takes a good part of the deploy.
- **A distributed cache**, such as `sccache` or the build cache of Gradle, when compiling takes minutes and the Namespaces live for a short time.
- **[Divert](https://www.okteto.com/docs/application-environments/divert/)**, when the application has about 20 services and most changes touch one or two. The `okteto-divert` skill does it.

## Report

One table, with real measurements in seconds, and the part that explains each difference:

| Scenario | Before | After | Why |
|---|---|---|---|
| Build, one line of code | 94 s | 21 s | The dependencies are `CACHED`, and the compiler reuses its cache |
| Build, one dependency | 90 s | 35 s | Cache mount for npm |
| Build, from scratch | 180 s | 170 s | |
| Context of the build | 310 MB | 1.2 MB | Allowlist |
| `okteto deploy` | | | |
| `okteto test`, second run | | | |

Then what you tried and discarded, what you recommend and didn't apply, and what you couldn't measure. The numbers of this table are an example: never report one that you didn't measure.
