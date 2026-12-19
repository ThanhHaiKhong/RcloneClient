import Dependencies
import RcloneClient

extension RcloneClient: DependencyKey {
    public static let liveValue: RcloneClient = {
        let engine = Engine()
        return RcloneClient(
            start: { try await engine.start(configFile: $0) },
            createRemote: { try await engine.createRemote($0) },
            deleteRemote: { try await engine.deleteRemote($0) },
            remotes: { try await engine.remotes() },
            upload: { engine.copy(.upload($0, to: $1)) },
            download: { engine.copy(.download($0, to: $1)) },
            cancel: { await engine.cancel($0) },
            deleteFile: { try await engine.deleteFile($0) },
            folders: { try await engine.folders(in: $0) },
            files: { try await engine.files(in: $0) },
            encryptedFiles: { try await engine.encryptedFiles(in: $0, using: $1) },
            makeFolder: { try await engine.makeFolder($0) },
            deleteFolder: { try await engine.deleteFolder($0) },
            moveFolder: { try await engine.moveFolder($0, to: $1) },
            space: { try await engine.space(on: $0) }
        )
    }()
}
