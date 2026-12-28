# Languages

What changes in each language: images, caches, hot reload, debugger, and tests. The data comes from the [language guides](https://www.okteto.com/docs/application-environments/develop/), which have the complete files. Read the guide of the language if you need more than this table.

Use the version that the repo declares. `<v>` is never `latest`.

| Language | `dev` image | `prod` image | Cache mounts and `caches` |
|---|---|---|---|
| Go | `golang:<v>-trixie` | `debian:trixie-slim`, with the binary | `/go/pkg/mod`, `/root/.cache/go-build` |
| Node.js | `node:<v>-trixie-slim` | the same, with `npm ci --omit=dev` | `/root/.npm` |
| Python | `python:<v>-trixie` | `python:<v>-slim-trixie` | `/root/.cache/pip` |
| Java, Maven | `eclipse-temurin:<v>-jdk` | `eclipse-temurin:<v>-jre`, with the JAR | `/root/.m2` |
| Java, Gradle | `eclipse-temurin:<v>-jdk` | `eclipse-temurin:<v>-jre`, with the JAR | `/root/.gradle` |
| PHP | `php:<v>-cli-trixie` | `php:<v>-cli-alpine`, or the FPM or Apache image of the repo | `/root/.composer/cache` |
| Ruby | `ruby:<v>-trixie` | `ruby:<v>-slim-trixie` | `/usr/local/bundle/cache` |
| Rust | `rust:<v>-trixie` | `debian:trixie-slim`, with the binary | `/usr/local/cargo/registry`, and the folder of `CARGO_TARGET_DIR` |
| .NET | `mcr.microsoft.com/dotnet/sdk:<v>` | `mcr.microsoft.com/dotnet/aspnet:<v>` | `/root/.nuget/packages` |

If the current image is Alpine and the application compiles native packages, keep Alpine in both stages: a package compiled for one system library doesn't work with the other.

| Language | Hot reload, in `dev.command` | Debugger | `.stignore`, besides `.git` and the IDE |
|---|---|---|---|
| Go | `air`, installed in the `dev` stage | Delve, `forward: 2345`, with `SYS_PTRACE` | the binaries, `/tmp`, `__debug_bin*` |
| Node.js | the `dev` script of the repo, or `node --watch --inspect <file>` | `forward: 9229` | `/node_modules`, `/dist`, `/.next` |
| Python | `uvicorn <app> --reload`, `flask run --debug`, or `manage.py runserver 0.0.0.0:<port>` | PyCharm, `reverse: 9000`. `debugpy`, `forward: 5678` | `__pycache__`, `.venv`, `/.pytest_cache` |
| Java, Maven | `spring-boot:run` with `spring-boot-devtools`, and another process that compiles when `src` changes | `forward: 5005` | `/target` |
| Java, Gradle | `./gradlew --continuous classes` and `./gradlew bootRun`, both at once | `forward: 5005` | `/build`, `/.gradle` |
| PHP | none, PHP reads the files in each request | Xdebug, `reverse: 9003` | `/vendor` |
| Ruby | the reloader of the framework | `rdbg`, `forward: 1234` | `/vendor/bundle`, `/.bundle`, `/coverage` |
| Rust | `watchexec --restart --watch src -- cargo run` | LLDB, `forward: 2345` and `2346`, with `SYS_PTRACE` | `/target` |
| .NET | `dotnet watch` | `vsdbg`, with `SYS_PTRACE` | `bin`, `obj` |

`SYS_PTRACE` goes in `securityContext.capabilities.add` of the `dev` section. Add the debugger only if the user wants it.

## Details that cause failures

**All:** the server must listen on `0.0.0.0`. On `127.0.0.1`, the pod is ready and the endpoint answers `502`.

**Go.** `go mod download` before the code isn't necessary with the two cache mounts. To put a private module in the build, use a secret, not a token in `args`.

**Node.js.**
- The npm cache keeps the downloads, not `node_modules`: `npm ci` still installs them, faster. With Yarn, the cache is the folder of `yarn cache dir`. With pnpm, it's the folder of `pnpm store path`.
- Tests run `npm ci` first, because their container starts from the files of the repo, which replace the working directory of the image.
- In a monorepo with workspaces, the context is the root: copy every `package.json` before `npm ci`.

**Python.**
- Without `requirements.txt`, use the tool of the repo. `uv` keeps its cache in `/root/.cache/uv`, and Poetry in `/root/.cache/pypoetry`.
- Don't create a virtual environment inside the synchronized folder: the one of the laptop would replace it.

**Java.**
- Use the wrapper of the repo, `./mvnw` or `./gradlew`. Its distribution is also in the cache.
- Copy the wrapper files in `.dockerignore`: `.mvn/wrapper` or `gradle/wrapper`.
- In Docker, use `./gradlew --no-daemon`.

**PHP.** Disable Xdebug in the tests, `XDEBUG_MODE=off`, or they're several times slower.

**Rust.** Set `CARGO_TARGET_DIR` out of the working directory, such as `/usr/src/target`, so the build and the tests use the same path. The binary is in a cache mount, so `cp` it to the image in the same `RUN`.

**.NET.** Copy the `.csproj` files and run `dotnet restore` before the code. Exclude `**/bin/**` and `**/obj/**` at the end of `.dockerignore`.

## Tests in each language

| Language | Command, if the repo has none | Report for `artifacts` |
|---|---|---|
| Go | `go test -coverprofile=coverage.out ./...` | `coverage.out` |
| Node.js | `npm ci`, then `npm test` | the one of the framework |
| Python | `pip install -r requirements-test.txt`, then `pytest --junitxml=report.xml` | `report.xml` |
| Java | `./mvnw test` or `./gradlew test` | `target/surefire-reports` or `build/reports/tests/test` |
| PHP | `composer install`, then `vendor/bin/phpunit --log-junit junit.xml` | `junit.xml` |
| Ruby | `bundle install`, then `bundle exec rspec` or `rake test` | `coverage` |
| Rust | `cargo test` | none |
| .NET | `dotnet test` | the `.trx` file |
