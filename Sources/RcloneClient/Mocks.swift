import Dependencies
import Foundation

extension DependencyValues {
    public var rclone: RcloneClient {
        get { self[RcloneClient.self] }
        set { self[RcloneClient.self] = newValue }
    }
}

extension RcloneClient: TestDependencyKey {
    public static let previewValue = Self.happy
    public static let testValue = Self()
}

private enum MockConstants {
    static let stepDelay: Duration = .milliseconds(100)
    static let fileBytes: Int64 = 4_000_000
    static let folderNames = ["CAPTUREs", "Photos"]
}

extension RcloneClient {
    public static let happy = Self(
        start: { _ in },
        createRemote: { _ in },
        deleteRemote: { _ in },
        remotes: { ["gdrive"] },
        upload: { _, _ in sentFile() },
        download: { _, _ in sentFile() },
        cancel: { _ in },
        folders: { parent in MockConstants.folderNames.map(parent.appending) },
        encryptedFiles: { _, _ in [RemoteFile(name: "Backup.mov", size: MockConstants.fileBytes)] },
        makeFolder: { _ in }
    )

    public static let noop = Self(
        start: { _ in },
        createRemote: { _ in },
        deleteRemote: { _ in },
        remotes: { [] },
        upload: { _, _ in AsyncThrowingStream { _ in } },
        download: { _, _ in AsyncThrowingStream { _ in } },
        cancel: { _ in },
        folders: { _ in [] },
        encryptedFiles: { _, _ in [] },
        makeFolder: { _ in }
    )

    /// A file going in two halves, one step apart.
    private static func sentFile() -> AsyncThrowingStream<Transfer, any Swift.Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for sentBytes in [MockConstants.fileBytes / 2, MockConstants.fileBytes] {
                        try await Task.sleep(for: MockConstants.stepDelay)
                        continuation.yield(
                            Transfer(
                                id: Transfer.ID(rawValue: 1),
                                sentBytes: sentBytes,
                                totalBytes: MockConstants.fileBytes,
                                isFinished: sentBytes == MockConstants.fileBytes
                            )
                        )
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
