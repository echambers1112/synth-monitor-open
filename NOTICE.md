# Third-party software

The Synthetic Monitor's own code is licensed under the MIT License (see `LICENSE`).

It is delivered as two container images, `scilo-synth-monitor-monitor` and
`scilo-synth-monitor-nginx`. They also contain third-party software, each component
under its own licence and distributed unmodified, as built by its upstream project.
Nothing here changes the terms of any component.

## Where each component's notices are

Every component's own copyright and licence notices are inside the image that
contains it:

| Component | Image | Notices in the image |
|---|---|---|
| Debian packages | monitor | `/usr/share/doc/<package>/copyright` |
| Node.js | monitor | `/usr/local/LICENSE` |
| npm packages | monitor | Each package's own licence file, in its folder under `/app/node_modules` or `/usr/local/lib/node_modules` |
| Chromium headless shell, installed by Playwright | monitor | `/opt/browsers/chromium_headless_shell-*/chrome-headless-shell-linux64/LICENSE.headless_shell` |
| FFmpeg, installed by Playwright | monitor | `/opt/browsers/ffmpeg-*/COPYING.LGPLv2.1` |
| Alpine Linux packages | nginx | `/usr/share/licenses/<package>/` where Alpine installs one; otherwise in the package's source (below) |

To read one, for example Node.js's:

```bash
podman run --rm --entrypoint cat scilo-synth-monitor-monitor:latest /usr/local/LICENSE
```

## Source code

Some of these components are licensed under the GNU General Public License (GPL)
or the GNU Lesser General Public License (LGPL). The complete source code of each
is published by its upstream project:

- **Debian packages** (monitor image): the Debian snapshot archive, at
  `https://snapshot.debian.org/package/<source package>/<version>/`. To list the
  source packages and versions in the image:

  ```bash
  podman run --rm --entrypoint dpkg-query scilo-synth-monitor-monitor:latest \
    -W -f '${source:Package} ${source:Version}\n'
  ```

- **Alpine Linux packages** (nginx image): the Alpine aports repository,
  `https://gitlab.alpinelinux.org/alpine/aports`, at the tag for the image's Alpine
  release (`cat /etc/alpine-release` in the image). The nginx packages come from
  nginx.org: source at `https://nginx.org/en/download.html`, packaging at
  `https://github.com/nginx/pkg-oss`.

- **FFmpeg** (monitor image): `https://github.com/FFmpeg/FFmpeg`, at the release
  tag the binary reports. The binary also prints the configuration it was built
  with:

  ```bash
  podman run --rm --entrypoint sh scilo-synth-monitor-monitor:latest \
    -c '/opt/browsers/ffmpeg-*/ffmpeg-linux -version'
  ```

- **Chromium** (monitor image): `https://chromium.googlesource.com/chromium/src`,
  at the tag for the version Playwright installed. To read the version:

  ```bash
  podman run --rm --entrypoint node scilo-synth-monitor-monitor:latest -p \
    "require('/app/node_modules/playwright-core/browsers.json').browsers.find(b => b.name === 'chromium-headless-shell').browserVersion"
  ```

With Docker, use `docker` in place of `podman` in each command.
