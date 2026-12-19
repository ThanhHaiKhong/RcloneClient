import Dependencies
import DependenciesMacros
import Foundation

@DependencyClient
public struct RcloneClient: Sendable {
    public var start: @Sendable (_ configFile: URL) async throws -> Void
    public var createRemote: @Sendable (_ remote: Remote) async throws -> Void
    public var deleteRemote: @Sendable (_ name: Remote.Name) async throws -> Void
    public var remotes: @Sendable () async throws -> [Remote.Name]
    public var upload:
        @Sendable (_ file: URL, _ destination: Destination) -> AsyncThrowingStream<Transfer, any Swift.Error> = {
            _,
            _ in
            AsyncThrowingStream { $0.finish() }
        }
    /// Copies the file at `source` to the local `file`, decrypting it when `source` is encrypted.
    public var download:
        @Sendable (_ source: Destination, _ file: URL) -> AsyncThrowingStream<Transfer, any Swift.Error> = {
            _,
            _ in
            AsyncThrowingStream { $0.finish() }
        }
    public var cancel: @Sendable (_ transfer: Transfer.ID) async -> Void
    /// Deletes one file; an encrypted `file` is found by the name it was copied under.
    public var deleteFile: @Sendable (_ file: Destination) async throws -> Void
    /// The folders directly inside `parent`, by name.
    public var folders: @Sendable (_ parent: Folder) async throws -> [Folder]
    /// The files directly inside `folder`, under the names they are stored with.
    public var files: @Sendable (_ folder: Folder) async throws -> [RemoteFile]
    public var encryptedFiles: @Sendable (_ folder: Folder, _ encryption: Encryption) async throws -> [RemoteFile]
    public var makeFolder: @Sendable (_ folder: Folder) async throws -> Void
    /// Deletes `folder` and everything inside it.
    public var deleteFolder: @Sendable (_ folder: Folder) async throws -> Void
    /// Moves `folder` and everything inside it to `destination`, an existing destination taking in its contents.
    public var moveFolder: @Sendable (_ folder: Folder, _ destination: Folder) async throws -> Void
    public var space: @Sendable (_ remote: Remote.Name) async throws -> Space
}
