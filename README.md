# RcloneClient

[rclone](https://rclone.org) inside an iOS app, behind a dependency client for apps built with
[`swift-dependencies`](https://github.com/pointfreeco/swift-dependencies) or
[The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture).
One API copies a file to any cloud rclone supports; only the backends you build in are linked.

The package ships two products:

- **`RcloneClient`**: the interface, models and mocks only. It is safe for tests and previews.
- **`RcloneClientLive`**: the live `DependencyKey`, which links the engine.

## Installation

```swift
.package(url: "https://github.com/ThanhHaiKhong/RcloneClient.git", from: "1.2.0"),
```

Add `RcloneClient` to your feature targets and `RcloneClientLive` to your app target. Import
`RcloneClientLive` once in the app so the live value is linked.

## Usage

```swift
@Dependency(\.rclone) var rclone

try await rclone.start(configFile)                       // sets rclone.conf's path; call before anything else
try await rclone.createRemote(
    RcloneClient.Remote(
        name: "gdrive",
        kind: .drive,
        parameters: [
            "client_id": clientID,                         // your own OAuth client
            "token": tokenJSON,                            // {"access_token","refresh_token","expiry","token_type"}
            "scope": "drive.file",
            "config_refresh_token": "false",               // answers rclone's own questions
            "config_change_team_drive": "false",
        ]
    )
)
for try await transfer in rclone.upload(file, .init(remote: "gdrive", folder: "Photos", fileName: "a.jpg")) {
    print(transfer.fractionCompleted)
}
```

Sign-in is yours: get the token with your app's OAuth flow and hand it to `createRemote`; rclone refreshes
it from then on. `createRemote` throws `.unanswered(question:)` when rclone still wants an answer; pass it
as another parameter.

## API

| Member | What it does |
|---|---|
| `start(_ configFile: URL)` | Loads the engine once, creates the file's folder and points rclone at it (`config/setpath`). |
| `createRemote(_:)` | `config/create`, non-interactive. |
| `deleteRemote(_:)` | `config/delete`. |
| `remotes()` | `config/listremotes`. |
| `upload(_ file: URL, _ destination:)` | `operations/copyfile` as an async job; yields a `Transfer` about every half second from `job/status` and the job's own `core/stats` group (bytes sent and total, the current speed and the time left), and stops the job when the stream is cancelled. |
| `cancel(_:)` | `job/stop`. |
| `folders(_ parent:)` | `operations/list` with `dirsOnly`: the folders directly inside `parent`, sorted by name as Finder sorts them. |
| `makeFolder(_:)` | `operations/mkdir`. |

A `Folder` is a remote and a path from its root (`""` for the root); `appending(_:)` goes one level down.
On Google Drive with the `drive.file` scope, a listing holds only the folders your app made.

The engine runs inside the app's process: a transfer pauses while iOS suspends the app.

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
