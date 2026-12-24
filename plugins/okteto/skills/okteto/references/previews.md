# Deploy a Preview Environment by hand

Only when the CI of the repo doesn't do it. To configure it in the CI, use the `okteto-setup` skill.

## Deploy

A Preview Environment deploys **the branch in the remote repository**, not the files of the laptop. If there are changes without a commit or a push, show them, and ask before you push them.

```bash
okteto preview deploy <name> --branch <branch> --scope personal --timeout 15m --log-output plain
okteto preview endpoints <name>
```

- **Always give it a name**, such as `pr-1234`, or the branch. The same name updates the same Preview Environment. Without it, each deploy creates another one. It's also the name of its Namespace: lowercase letters, numbers, and `-`.
- **`--scope`:** `global`, the default, gives access to everyone in the Okteto instance. `personal` keeps it for the user, who can share it with others in the Okteto UI. Ask which one, if it isn't clear.
- **`--sourceUrl <url>`** links the pull request in the Okteto UI, and **`--var KEY=VALUE`** sets a variable of the deploy.
- **Tests:** `okteto test -n <name>`, like in any other Namespace.

## Share it

`okteto preview endpoints <name> -o md` prints the endpoints for a comment in the pull request. The page in the Okteto UI is `<okteto URL>/previews/<name>`. Post a comment only if the user asks for it.

## Clean up

A Preview Environment deployed by hand isn't deleted when the pull request closes. Say it in the report, with the command:

```bash
okteto preview destroy <name>
```

Run it only for the ones that you deployed, and when nobody needs the link. `okteto preview sleep <name>` stops its pods and keeps everything, and `okteto preview wake <name>` starts them again.
