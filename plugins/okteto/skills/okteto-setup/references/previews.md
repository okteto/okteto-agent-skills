# Preview Environments in CI

A Preview Environment deploys the branch of a pull request with the same Okteto Manifest, and CI runs the same tests against it. Two workflows do it: one deploys and tests when the pull request opens or changes, and the other destroys it when the pull request closes.

The complete guides are [GitHub Actions](https://www.okteto.com/docs/previews/using-github-actions/), [GitLab CI/CD](https://www.okteto.com/docs/previews/using-gitlab-cicd/), and [other CI tools](https://www.okteto.com/docs/previews/using-other-ci-tools/).

## Before you write the workflow

- `okteto deploy` must work already. The Preview Environment deploys what is in the branch, not the files of the laptop.
- Read the workflows that exist. If one builds and tests the application, ask whether the new one replaces its tests or adds to them.
- Use the default branch of the repo in `branches`, and the default branch of the manifest if it isn't in the root.
- Decide which tests run. `tests` runs only the ones in its list, and `profiles` adds the tests of those profiles to the ones without a profile. They can't be combined.

## GitHub Actions

```yaml
# .github/workflows/preview.yaml
on:
  pull_request:
    branches:
      - main

permissions:
  contents: read
  pull-requests: write

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: false

jobs:
  preview:
    runs-on: ubuntu-latest
    steps:
      - name: Context
        uses: okteto/context@latest
        with:
          url: ${{ secrets.OKTETO_CONTEXT }}
          token: ${{ secrets.OKTETO_TOKEN }}

      - name: Deploy preview environment
        uses: okteto/deploy-preview@latest
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
        with:
          name: pr-${{ github.event.number }}
          timeout: 15m

      - name: Checkout code
        uses: actions/checkout@v7

      - name: Run tests
        uses: okteto/test@latest
        with:
          namespace: pr-${{ github.event.number }}
          profiles: e2e
```

```yaml
# .github/workflows/preview-closed.yaml
on:
  pull_request:
    types:
      - closed

jobs:
  closed:
    runs-on: ubuntu-latest
    steps:
      - name: Context
        uses: okteto/context@latest
        with:
          url: ${{ secrets.OKTETO_CONTEXT }}
          token: ${{ secrets.OKTETO_TOKEN }}

      - name: Destroy preview environment
        uses: okteto/destroy-preview@latest
        with:
          name: pr-${{ github.event.number }}
```

- **`cancel-in-progress: false`:** canceling a deploy leaves the Preview Environment half deployed.
- **`permissions`:** without `pull-requests: write`, the comment with the URL fails in many repos.
- **The same name in both workflows**, with the number of the pull request. Without a name, each run creates another Preview Environment.
- **The comment with the URL is automatic** with `GITHUB_TOKEN`. Don't add another one.
- **Reports:** upload the `artifacts` of the tests with `actions/upload-artifact` and `if: ${{ !cancelled() }}`, so they're there when a test fails.

## GitLab CI/CD and other tools

Without actions, the pipeline runs the CLI, with the image `ghcr.io/okteto/okteto:stable` and the variables `OKTETO_CONTEXT` and `OKTETO_TOKEN`:

```bash
okteto preview deploy mr-<number> --branch <branch> --repository <url> --wait
okteto test --namespace mr-<number>
okteto preview destroy mr-<number>
```

Copy the complete pipeline from the guide of GitLab: it publishes the URL in the merge request, and it destroys the Preview Environment when the branch is deleted.

## What the user has to do

You can't do this part. Put it in the report:

1. Create the secrets `OKTETO_CONTEXT`, the URL of the Okteto instance, and `OKTETO_TOKEN`, an [Admin Access Token](https://www.okteto.com/docs/admin/admin-access-tokens/), which only an Admin can create.
2. Add the variables that the deploy needs to the Okteto UI, or to the `variables` input.
3. Open a pull request. It's the first real run of the workflow.

Pull requests from forks don't receive the secrets, so they don't get a Preview Environment. Don't solve it with `pull_request_target`: it gives the secrets to code that nobody has reviewed.
