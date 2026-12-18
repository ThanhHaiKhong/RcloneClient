# RcloneClient

[rclone](https://rclone.org) inside an iOS app, behind a dependency client for apps built with
[`swift-dependencies`](https://github.com/pointfreeco/swift-dependencies) or
[The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture).
One API copies a file to any cloud rclone supports; only the backends you build in are linked.

## The engine

`scripts/build-engine.sh` builds rclone as a C static library (`librclone`) for the iOS device and
simulator, and packs both into `Rclone.xcframework`:

```sh
scripts/build-engine.sh v1.76.1 drive dropbox local
```

Each engine build is published as a GitHub Release named `engine-<rclone version>` with the zip
attached, and `Package.swift` pins it as a binary target by URL and checksum.

| Release | rclone | Backends |
|---|---|---|
| `engine-v1.76.1` | v1.76.1 | drive, dropbox, local |

## Licence

MIT, see `LICENSE`. The engine links rclone (MIT) and the Go modules its backends use, each under
its own licence; see each module's licence in the Go module cache when you ship it.
