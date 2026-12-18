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
    /// The folders directly inside `parent`, by name.
    public var folders: @Sendable (_ parent: Folder) async throws -> [Folder]
    public var encryptedFiles: @Sendable (_ folder: Folder, _ encryption: Encryption) async throws -> [RemoteFile]
    public var makeFolder: @Sendable (_ folder: Folder) async throws -> Void
}
