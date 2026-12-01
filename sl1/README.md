# Synthetic Monitor PowerPack

The SL1 side of the Synthetic Monitor ships as one PowerPack file. It is not in the
deploy zip: at about 19 MB it is published as a file of its own beside the bundle, in the
same release, because it is imported into SL1 from a browser rather than deployed on the
monitor host.

| | |
|---|---|
| File | `Synthetic_Monitor_Version-0_10.em7pp` |
| Version | **0.10** (build revision 4) |
| Where | Attached to the release this bundle came from |
| Checksum | In that release's `SHA256SUMS.txt`, with the other release files |
| SL1 | 12.3 or later (built on 12.3.1; proven on 12.3.1 and 12.5.5) |
| Monitor | v0.26.0 or later for endpoint devices and for renamed tests keeping their device. An older monitor keeps collecting: discovery falls back to the test's name |
| Licence | **Administrative**, embedded: installed content is editable and exportable |
| Execution environment | Low-code Tools v104, carried inside the file |

Verify the download before importing it, in the folder where you saved the release files:

```bash
sha256sum -c SHA256SUMS.txt --ignore-missing
```

The line for the `.em7pp` must read `OK`. The checksum SL1 shows on its own *Build /
Export* page is not the file's SHA-256 and will not match; use `SHA256SUMS.txt`.

## What it contains

Eight Dynamic Applications:

- *Synth Monitor: Steps* and *Synth Monitor: Monitor Health*, as in 0.6, with the *Slow
  step (s)* threshold;
- *Synth Monitor: Transactions*: the run's own pass or fail, the test's Apdex score against
  its target, and the page-vitals streak, with the *Runs below target (K)* threshold;
- *Synth Monitor: Discovery*: one device per test under a root device per monitor;
- *Synth Monitor: SLO Discovery* and *Synth Monitor: SLO*: one device per SLO, with its
  availability, speed, error budget and burn rates, and the *Burn rate multiple (K)* and
  *Minimum bad runs (M)* thresholds;
- *Synth Monitor: Endpoint Discovery* and *Synth Monitor: Endpoint*: one device per
  endpoint the monitor checks, with its certificate and DNS figures and the expiry, lookup
  and missed-check thresholds.

*Discovery* and *Monitor Health* identify each test by its fixed key, so a renamed test
keeps its device (with SL1's *Preserve Hostname* off on that device).

Also four device classes (*Synthetic Monitor | Monitor*, *| Test*, *| SLO*, *| Endpoint*),
the *Synthetic Monitor* Guided Discovery card, 32 event policies with write-ups, the
*Synthetic Monitoring* dashboard and the *Synthetic Monitor: Skylar One* service template.
The full list is in the [manual's reference chapter](../docs/manual/08-reference.md); the
readable definitions are the `docs/sl1-*.yml` files.

Nothing installed from 0.6 changes, and a monitor connected by group keeps collecting.

It does **not** contain a credential, virtual devices, or their alignment; Chapter 4 of
the manual sets those up.

## Versions

| Version | Status |
|---|---|
| 0.10 | **Current.** Adds endpoint devices: *Synth Monitor: Endpoint Discovery*, *Synth Monitor: Endpoint*, the *Synthetic Monitor \| Endpoint* class and 14 endpoint event policies. *Discovery* and *Monitor Health* identify a test by its fixed key, so a renamed test keeps its device. Installed over 0.9, it also corrects the four SLO event policies' write-ups. Built on SL1 12.3.1; every endpoint event raised and cleared on 12.3.1 and 12.5.5 on test payloads; proven by delete-and-reinstall on 12.3.1 and by installing over 0.9 on 12.5.5 |
| 0.9.1 | Previous. The same content as 0.9, built on SL1 12.3.1 so that it installs on 12.3 and 12.4 (0.9 needs 12.5). The four SLO event policies' descriptions now describe the SLO events; 0.9 carried the Transactions text there. Proven by delete-and-reinstall on 12.3.1 |
| 0.9 | Previous. Adds SLO devices: *Synth Monitor: SLO Discovery*, *Synth Monitor: SLO*, the *Synthetic Monitor \| SLO* class, and the *burning fast* (Major) and *budget exhausted* (Critical) events with their clears. Needs monitor v0.24.0 or later for SLOs. Proven by delete-and-reinstall from the exported file |
| 0.8 | Not released on its own; included in 0.9. Adds discovery and the *Synthetic Monitor* card |
| 0.7 | Not released on its own; included in 0.9. Adds *Synth Monitor: Transactions* (transaction failed, Apdex below target and page vitals poor alerts, with the *Runs below target (K)* threshold) |
| 0.6 | Previous. Adds the slow-step Minor alert. Proven by delete-and-reinstall from the exported file |
| 0.5 | **Withdrawn.** Built without an embedded licence, so SL1 installs it only on the system it was built on (*License key is missing*) |

Installing it: [Chapter 4, Connecting Skylar One](../docs/manual/04-connecting-skylar-one.md).
