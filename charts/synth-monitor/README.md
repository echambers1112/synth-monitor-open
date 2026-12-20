# Synthetic Monitor Helm chart

This chart deploys the Synthetic Monitor on OpenShift or Kubernetes, in one of three ways:

- **A control plane with pools of workers.** The control plane holds the database, the UI and the API that Skylar One polls. Workers run the tests.
- **An all-in-one monitor.** One pod does everything, as a Docker or Podman install does.
- **Workers only**, pointed at a control plane that runs somewhere else.

It is built for GitOps. ArgoCD (or Flux) renders the chart with your values file, and nothing in the chart or the values file is a secret. Every credential is read from a Secret **by name**, so SealedSecrets, External Secrets or a vault's own sync fit as they are.

The settings it uses were proven on an OpenShift (MicroShift 4.22) cluster under the default `restricted-v2` security policy with the namespace's random UID, and no relaxation was needed. The claim numbers in the templates' comments (C6, C11 and so on) refer to that proof's claims ledger.

## What you provide

| What | Where | Notes |
|---|---|---|
| The image, in a registry the cluster can pull from | `image.repository`, `image.tag` or `image.digest` | Releases ship the image as a tarball: `docker load`, then tag and push it to your registry. Pin by digest in production. |
| The UI's host name | `route.host`, or `ingress.host` | Skylar One and people use this. A Route is reached by host name only: an IP address gets the router's 503. |
| The router's source range | `tls.routerSource` | The addresses the OpenShift router connects from. That is the pod network when routers run on it, and the nodes' addresses when they use host networking. Forwarded client addresses are believed only from here, so sign-in throttling and the audit log see the real client. |
| Block storage | `controlPlane.persistence.storageClass` and `workers.defaults.persistence.storageClass` | ReadWriteOnce. **Not NFS**: the database is SQLite. |
| A join token per worker pool | Secret named in `joinTokenSecret` | See *Secrets* below. |
| Test credentials | Secrets named in `credentialsSecrets` | Each key becomes an environment variable on the worker, and each test receives only the names it declares. |

## Secrets

The chart creates **no** Secrets and never holds a value. You create these, as SealedSecrets or by any other means:

| Secret | Keys | Used by | When |
|---|---|---|---|
| `worker-join-token` (or the name in each pool's `joinTokenSecret`) | `token` | Workers, at first enrollment only | Create it after you claim the control plane and issue a token (*Install*, step 3). Delete it once the workers have enrolled: each worker keeps its identity on its own volume, and the reference is optional, so pods still start. |
| Each name in `credentialsSecrets` | One key per variable a test declares, e.g. `SHOP_USER` | Workers | Any time. Names starting `AUTH_` or `VAULT_` are refused for tests. |
| Anything in `controlPlane.envFrom` | e.g. the LDAP or OIDC settings from the manual's *Security* chapter | Control plane | Before installing, if sign-in uses a directory. |
| `tls.secretName` | `tls.crt`, `tls.key` | Control plane sidecar | Only without OpenShift's service CA (`tls.serviceCA: false`). |

The monitor's own session key is created by the monitor on its volume. Treat the volumes, and any snapshot of them, as secrets. On every pod start, the kubelet's fsGroup handling makes the monitor's owner-only files group-readable, so file modes do not protect them.

## Install

1. **Values.** Start from `examples/openshift-split.yaml` and set the image, `route.host`, `tls.routerSource` and the storage classes. Commit it to your GitOps repo, and point an ArgoCD Application at this chart (path `charts/synth-monitor`) with that values file.
2. **Claim the monitor.** On first start, the control plane prints a one-time setup code to its log:

   ```bash
   oc logs deploy/<release>-control-plane -c monitor | grep -A2 'setup code'
   ```

   Open `https://<route.host>/setup`, enter the code, and create the first Admin. Alternatively, create one from the command line:

   ```bash
   oc exec deploy/<release>-control-plane -c monitor -- node dist/cli/accounts.js create-admin <username>
   ```

3. **Join token.** On the **Deployment** page, issue a worker join token with the pool's location and zone. Put it in the pool's Secret (as a SealedSecret, or `oc create secret generic worker-join-token --from-file=token=<file>`). The workers enroll within a minute and appear on the Deployment page.
4. **Delete the join-token Secret** once every worker has enrolled, and revoke the token on the Deployment page.
5. **Skylar One.** Use the PowerPack and Guided Discovery card as for any install, with a credential that names `route.host` on port 443. The collector must be able to resolve that name.

## Upgrade

Change `image.tag` (or `image.digest`) and commit. Then:

- **The control plane stops, then starts on the new image.** It never runs two copies at once. Before the new image opens the database, the `db-guard` init container copies it to `backups/` on the same volume with SQLite's `VACUUM INTO`. It keeps the newest `controlPlane.backup.keep` copies (default 2), so size the volume for them. The new image then migrates the database, if the release changes the schema, before it becomes Ready. The startup probe allows 10 minutes for that.
- **Workers are replaced one at a time.** Each finishes the run it has in flight first (up to 5 minutes), so a pool of N workers takes about N × 3 minutes.
- **Upgrade the control plane first, or both together.** A control plane accepts workers on its own protocol version and the one before.

The release notes say whether a release changes the schema.

## Roll back

There are two kinds of rollback. Choose by whether the release you are leaving changed the schema.

**The release did not change the schema, or only added columns.** Revert the commit (or set the previous `image.tag`). The older image starts on the database as it is and ignores what it does not know. The release notes say when a migration is of this kind. For example, v0.29.0 → v0.28.1 (schema 34 on a schema-32 image) was tested this way, and tests kept running with no gap.

**The release changed the schema in a way the older image cannot read.** Revert the image *and* restore the copy taken before the upgrade, in one commit:

1. Find the copy's name. The init container logged it when the upgrade started:

   ```bash
   oc logs deploy/<release>-control-plane -c db-guard
   oc exec deploy/<release>-control-plane -c monitor -- ls /data/backups
   ```

   It reads like `20261215T214500Z-scilo-synth-monitor-monitor_v0.28.1-before-scilo-synth-monitor-monitor_v0.29.0.db`.
2. Commit both changes: `image.tag` back to the previous release, and `controlPlane.restoreFrom: <that file name>`.
3. The control plane restarts. `db-guard` sets the current database aside as another backup, puts the named copy in place, and records that it did. Later restarts do not restore again. After a successful rollback, leave `restoreFrom` in place. Clearing it later is harmless.

What a restore loses: every run, test change and account change made since the upgrade. Workers keep running throughout and deliver what they hold, but results the control plane had already accepted after the upgrade are gone with the newer database. Workers go back to the placements recorded in the copy and carry on. **A worker that enrolled after the copy was taken is unknown to it**: give that worker a new join token and an empty volume (delete its PVC), and it enrolls again.

The copy a rollback names is never pruned, so after a restore `backups/` can hold one more copy than `keep`.

## Reporting a problem

An Admin can build a support bundle from the control plane's **Deployment** page. For one that also holds the pods' state and every container's log, run `synth-support-bundle.sh` from the deploy zip's `scripts/support/`, wherever `oc` or `kubectl` reaches the cluster:

```bash
./synth-support-bundle.sh --kube --release <release> --namespace <namespace>
```

It finds the control plane and every worker pod by this chart's labels, collects the control plane's `monitor` and `tls` logs and each worker's log, samples every pod at once (6 minutes by default), and prints the archive's path. It reads pods through field templates only, never a Secret or the Helm values.

Where you can exec into the pod but cannot run the script, the support CLI writes the monitor's part of the bundle to stdout:

```bash
oc exec deploy/<release>-control-plane -c monitor -- node dist/cli/support.js bundle > support-bundle.tar.gz
```

That bundle holds no container log. To add the monitor's, pipe it in:

```bash
oc logs deploy/<release>-control-plane -c monitor --since=48h --timestamps \
  | oc exec -i deploy/<release>-control-plane -c monitor -- node dist/cli/support.js bundle --log-stdin > support-bundle.tar.gz
```

`kubectl` takes the same commands. Read the files before you send them. What each holds, and what is never included, is in the manual's support scripts reference (`docs/reference/support-scripts.md`).

## Things that look wrong but are not

- **A revoked worker stays Ready.** Its health check still answers. The Deployment page and Skylar One's Monitor Health show that it has stopped running tests.
- **Kubernetes' process limit does not set the worker's concurrency.** The pod PID limit applies to the pod's cgroup, and the container reads `pids.max = max`. Concurrency comes from the memory limit instead, about one run per 450 MB, so set `resources.limits.memory` deliberately (3 GiB gives 6).
- **A lost worker volume** makes a new worker. The old worker's tests move about 32 minutes later, and Skylar One shows `worker_lost` for that gap.
- **ArgoCD shows the CA ConfigMap as modified.** OpenShift's service CA writes the bundle into it. Add an `ignoreDifferences` entry for `/data` on that ConfigMap (`<release>-ca`) if your policy flags it.

## Without OpenShift

Set `route.enabled: false` and `ingress.enabled: true` (with `ingress.className`, `ingress.host`, `ingress.tlsSecret`), `networkPolicy.routerNamespace` to your ingress controller's namespace, and `tls.serviceCA: false` with `tls.secretName` naming a certificate for `<release>-control-plane.<namespace>.svc` (cert-manager can issue one). Workers then need `workers.caConfigMap` holding the issuing CA. Without OpenShift's SCCs, also set a non-root `runAsUser` and an `fsGroup` in your namespace policy, or the image's own user (1000) is used.
