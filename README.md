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
.package(url: "https://github.com/ThanhHaiKhong/RcloneClient.git", from: "1.5.1"),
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
| `download(_ source:, _ file: URL)` | `operations/copyfile` the other way, from the remote to a local file, with the same progress. |
| `cancel(_:)` | `job/stop`. |
| `deleteFile(_ file:)` | `operations/deletefile`; an encrypted `Destination` is found by the name it was copied under. The cloud decides what a delete keeps: Google Drive moves the file to its trash, Dropbox keeps it among its deleted files. |
| `files(_ folder:)` | `operations/list` with `filesOnly`, as an async job: the files directly inside the folder, with the names and sizes they are stored with; a missing folder has none. |
| `encryptedFiles(_ folder:, _ encryption:)` | Lists files directly inside the folder through a read-only crypt remote, returning decrypted names and sizes. |
| `folders(_ parent:)` | `operations/list` with `dirsOnly`: the folders directly inside `parent`, sorted by name as Finder sorts them. |
| `makeFolder(_:)` | `operations/mkdir`. |
| `deleteFolder(_:)` | `operations/purge`: the folder and everything inside it. The root throws `.rootFolderCannotChange`. |
| `moveFolder(_ folder:, _ destination:)` | `sync/move` with `deleteEmptySrcDirs`, as an async job: on one remote the cloud moves the folder in place where it can, else rclone moves it file by file into `destination` (an existing one takes in the contents) and the emptied folder is removed. The root, as either end, throws `.rootFolderCannotChange`. |
| `space(_ remote:)` | `operations/about`: the remote's total, used, free and trashed bytes, each nil when its cloud does not tell. |

A `Destination` set `encrypted(with: Encryption(password:))` is kept in rclone's
[crypt](https://rclone.org/crypt/) format: an upload encrypts the file's contents and its name under
the password and rclone's default salt, leaving the folders' names as they are, and a download decrypts
it. Nothing is saved in `rclone.conf`: the engine obscures the password with `core/obscure` and opens an
on-the-fly crypt remote (`:crypt,remote='gdrive:',password=…,directory_name_encryption=false:<folder>`)
for that one copy. rclone stores no key or salt on the remote, so the password is the only way back in;
with rclone on a computer, a crypt remote with that password and no salt reads the files.

A `Folder` is a remote and a path from its root (`""` for the root); `appending(_:)` goes one level down.
On Google Drive with the `drive.file` scope, a listing holds only the folders your app made.

The engine runs inside the app's process: a transfer pauses while iOS suspends the app.

## The engine

`scripts/build-engine.sh` builds rclone as a C static library (`librclone`) for the iOS device and
simulator, and packs both into `Rclone.xcframework`:

```sh
scripts/build-engine.sh v1.76.1 drive dropbox local
```

The crypt backend needs no entry: rclone's `fs/operations`, which the engine links for its copy
commands, imports it, so every engine build has it (a build naming `crypt` too came out the same
size, 31,184,712 bytes for the device library).

Each engine build is published as a GitHub Release named `engine-<rclone version>` with the zip
attached, and `Package.swift` pins it as a binary target by URL and checksum.

| Release | rclone | Backends |
|---|---|---|
| `engine-v1.76.1` | v1.76.1 | drive, dropbox, local (and crypt) |

## Licence

MIT, see `LICENSE`. The engine links rclone (MIT) and the Go modules its backends use, each under
its own licence; see each module's licence in the Go module cache when you ship it.
