# Troubleshoot okteto up

`okteto up <service>` works in layers, and each one needs the one before it. Find the first one that fails.

```
image → dev pod → volume → SSH → file synchronization → command → hot reload
```

You can't see the terminal of the developer. Ask for its last lines: they usually have the error. The rest is in files of their computer and in the cluster.

## 1. The state

```bash
ls -la ~/.okteto/<ns>/<service>/
cat ~/.okteto/<ns>/<service>/okteto.state
tail -50 ~/.okteto/<ns>/<service>/okteto.log
```

`okteto.state` says in which layer it is, and `okteto.pid` has the process:

| State | It's waiting for | Go to |
|---|---|---|
| `activating`, `starting` | The dev pod | [2](#2-the-dev-pod) |
| `attaching` | The volume | [3](#3-the-volume) |
| `pulling` | The image. The first time it can take minutes | [2](#2-the-dev-pod) |
| `startingSync`, `synchronizing` | The files | [4](#4-the-synchronization) |
| `ready` | Nothing: the problem is the command, the application, or the hot reload | [5](#5-hot-reload) |
| `failed` | It ended. The reason is at the end of `okteto.log` | |

- **No folder, or a process that isn't alive:** there's no session. `okteto up` ended, or it runs in another Namespace.
- **It stops at the start, without an error:** it may be asking something in the terminal, such as creating a `.stignore`, or which service to develop.

## 2. The dev pod

`okteto up` creates a copy of the workload, `<service>-okteto`, and scales the original to zero:

```bash
kubectl get deploy,sts,pods -n <ns> | grep <service>
kubectl describe pod -n <ns> -l interactive.dev.okteto.com
```

`Pending`, `ImagePullBackOff`, and `OOMKilled` have the same causes as in any other pod: use the playbooks of the skill. What is different here:

- **The name in `dev` doesn't exist in the cluster**, or the application isn't deployed: `okteto up <service> --deploy`.
- **`OOMKilled` while it compiles:** raise `dev.<service>.resources.limits.memory`.
- **The probes kill the container**, because the application takes longer to start in development. They're disabled by default: look for `probes` in the `dev` section.
- **Permissions:** the container runs as a user that can't write in the folder of `sync`. Set `securityContext.runAsUser`, or change the owner of the folder in the image.

## 3. The volume

Only if `persistentVolume.enabled` isn't `false`:

```bash
kubectl get pvc -n <ns>
kubectl exec -n <ns> <dev pod> -- df -h
```

- **`Pending`:** the StorageClass can't create it. `kubectl describe pvc` says why.
- **`Multi-Attach error`:** the volume is still attached to the node of the previous pod. It's usually solved in some minutes.
- **100% used,** or `there isn't enough disk space available to synchronize your files`: first ignore in `.stignore` what shouldn't travel, then raise `persistentVolume.size`.

## 4. The synchronization

Syncthing copies the files in both directions. It has a process on the computer and another one in the container.

`okteto status` waits until the synchronization starts, so give it a limit of time. Run it in your shell with a timeout, for example of 30 seconds:

```bash
okteto status <service> -n <ns>
tail -50 ~/.okteto/<ns>/<service>/syncthing.log
```

| What you see | Cause |
|---|---|
| The percentage moves slowly | Too many files. Look for the large folders that aren't in `.stignore`: `.git`, dependencies, and artifacts |
| It stays at the same percentage | A file that changes all the time, such as a log or an artifact that the application writes: ignore it. Or a file without read permission |
| `100%`, and the file isn't in the container | `.stignore` ignores it: **the first pattern that matches wins**. Or `sync` goes to another folder |
| The files of the container come back to the computer | Artifacts that are generated in the container: ignore them |
| `synchronization service is unresponsive`, or `disconnected` | The network, a VPN, or a computer that was sleeping. Start with the first step of the fixes |

To see each file, `okteto status <service> -n <ns> --info` prints the addresses of both Syncthing interfaces, and **a password: don't copy it to a report**. The developer can open them in the browser.

## 5. Hot reload

The file is in the container, `okteto exec <service> -n <ns> -- cat <file>` shows the change, and the application doesn't apply it:

- **The `command` doesn't reload.** With `bash`, the developer has to start the application. Compare it with the [guide of the language](https://www.okteto.com/docs/application-environments/develop/).
- **The watcher doesn't look at that folder**, or it ignores that extension.
- **The limit of watched files:** `okteto up` warns that `max_user_watches` is too low. An Admin raises it in the nodes. Meanwhile, use the option of the tool that checks the files from time to time.
- **It's something that isn't synchronized but built:** dependencies, the Dockerfile, or the manifest. It needs `okteto down`, a deploy, and `okteto up` again.
- **The application compiles with an error.** It's in the terminal of `okteto up`, and the previous version keeps answering.

## Fixes, from the smallest to the largest

Ask before each one, and go to the next one only if the problem is still there:

1. End `okteto up` with `Ctrl+C`, and run it again.
2. `okteto up <service> -n <ns> --reset`: it starts the synchronization again from zero. The files stay.
3. `okteto down <service> -n <ns>`, and then `okteto up`: it creates the dev pod again.
4. `okteto down <service> -n <ns> -v`: **it also deletes the volume.** What is only in the container is lost, such as the caches and the files that `.stignore` ignores. Say it before you ask.
5. `okteto doctor <service> -n <ns>`: a file with all the logs, for the Okteto support team.
