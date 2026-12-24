# Okteto

This repo runs in a Kubernetes cluster with [Okteto](https://www.okteto.com). Build, deploy, and test every change there, not on the laptop: a change is done when it runs in the cluster and its tests pass.

1. **Read `okteto.yaml`** (or `okteto.yml`). It has the images, the services, the tests, and a comment that says when to run each test.
2. **Use a Namespace of your own for each session**, named after the branch, with 6 random characters at the end: `okteto namespace create <ns> --use=false`. Pass `-n <ns>` to every `okteto` and `kubectl` command. Don't use `okteto namespace use`: it changes the Namespace of the developer.
3. **Repeat until it passes:**
   - `okteto deploy -n <ns> --wait` builds what changed, and deploys it.
   - `okteto test -n <ns>` runs the tests of every iteration.
   - `okteto test <test> -n <ns> -- <command>` repeats one case that fails. Then run the complete test again.
4. **When the change is done**, run the other tests with `okteto test -n <ns> --profile <name>`, and check it in a URL of `okteto endpoints -n <ns>`.
5. **Report** the tests that ran, the endpoints, and the Namespace. Ask before you delete it with `okteto namespace delete <ns>`.

Rules:

- **If the developer has `okteto up` running, only edit the code.** The files synchronize, and the application reloads. Don't build or deploy.
- **Don't run `okteto up`:** it's interactive. Give the command to the developer.
- **Change the cluster only with Okteto**, never with `kubectl apply`, `helm upgrade`, or `docker build`. `kubectl get`, `describe`, and `logs` are fine.
- **Never delete or destroy** something that you didn't create, and never use `okteto destroy` to fix a deploy.

For more, install the Okteto skills: `npx skills add okteto/okteto-agent-skills`.
