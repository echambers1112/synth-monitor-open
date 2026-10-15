# Synthetic Monitor PowerPack

The SL1 side of the Synthetic Monitor ships as one PowerPack file. It is not in the
deploy zip: at about 19 MB it is published as a file of its own beside the bundle, in the
same release, because it is imported into SL1 from a browser rather than deployed on the
monitor host.

| | |
|---|---|
| File | `Synthetic_Monitor_Version-0_6.em7pp` |
| Version | **0.6** (build revision 11) |
| Where | Attached to the release this bundle came from |
| Checksum | In that release's `SHA256SUMS.txt`, with the other release files |
| SL1 | 12.5 or later (built and proven on 12.5.5) |
| Licence | **Administrative**, embedded: installed content is editable and exportable |
| Execution environment | Low-code Tools v104, carried inside the file |

Verify the download before importing it, in the folder where you saved the release files:

```bash
sha256sum -c SHA256SUMS.txt --ignore-missing
```

The line for the `.em7pp` must read `OK`. The checksum SL1 shows on its own *Build /
Export* page is not the file's SHA-256 and will not match; use `SHA256SUMS.txt`.

## What it contains

Two Dynamic Applications (*Synth Monitor: Steps*, *Synth Monitor: Monitor Health*), the
*Slow step (s)* threshold, eight alerts, eight event policies with write-ups, the
*Synthetic Monitoring* dashboard and the *Synthetic Monitor: Skylar One* service template.
The full list is in the [manual's reference chapter](../docs/manual/08-reference.md); the
readable definitions are [`docs/sl1-dynamic-app.yml`](../docs/sl1-dynamic-app.yml) and
[`docs/sl1-monitor-health-app.yml`](../docs/sl1-monitor-health-app.yml).

It does **not** contain a credential, virtual devices, or their alignment; Chapter 4 of
the manual sets those up.

## Versions

| Version | Status |
|---|---|
| 0.6 | Current. Adds the slow-step Minor alert. Proven by delete-and-reinstall from the exported file |
| 0.5 | **Withdrawn.** Built without an embedded licence, so SL1 installs it only on the system it was built on (*License key is missing*) |

Installing it: [Chapter 4, Connecting Skylar One](../docs/manual/04-connecting-skylar-one.md).
