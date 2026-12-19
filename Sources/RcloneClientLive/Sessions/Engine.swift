import Foundation
import Rclone
import RcloneClient

actor Engine {
    /// A file going up to a remote, or coming down from one.
    enum Copy: Sendable {
        case upload(URL, to: RcloneClient.Destination)
        case download(RcloneClient.Destination, to: URL)
    }

    private var isStarted = false
    private let pollInterval: Duration = .milliseconds(500)
    private let succeeded: Int32 = 200

    func start(configFile: URL) throws {
        initializeLibraryOnce()
        try FileManager.default.createDirectory(
            at: configFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let _: NoReply = try call("config/setpath", SetPathRequest(path: configFile.path))
    }

    func createRemote(_ remote: RcloneClient.Remote) throws {
        let reply: CreateRemoteReply = try call("config/create", CreateRemoteRequest(remote))
        if let question = reply.unansweredQuestion {
            throw RcloneClient.Error.unanswered(question: question)
        }
    }

    func deleteRemote(_ name: RcloneClient.Remote.Name) throws {
        let _: NoReply = try call("config/delete", NameRequest(name: name.rawValue))
    }

    func remotes() throws -> [RcloneClient.Remote.Name] {
        let reply: RemotesReply = try call("config/listremotes", NoInput())
        return (reply.remotes ?? []).map(RcloneClient.Remote.Name.init(rawValue:))
    }

    nonisolated func copy(_ copy: Copy) -> AsyncThrowingStream<RcloneClient.Transfer, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task { await self.follow(copy, into: continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func cancel(_ transfer: RcloneClient.Transfer.ID) {
        _ = try? call("job/stop", JobRequest(jobid: transfer.rawValue)) as NoReply
    }

    func deleteFile(_ file: RcloneClient.Destination) throws {
        let _: NoReply = try call("operations/deletefile", place(of: file))
    }

    func folders(in parent: RcloneClient.Folder) throws -> [RcloneClient.Folder] {
        let reply: ListReply = try call("operations/list", ListFoldersRequest(parent))
        return reply.folders(in: parent)
    }

    func files(in folder: RcloneClient.Folder) async throws -> [RcloneClient.RemoteFile] {
        try await listFiles(at: Place(folder))
    }

    func encryptedFiles(
        in folder: RcloneClient.Folder,
        using encryption: RcloneClient.Encryption
    ) async throws -> [RcloneClient.RemoteFile] {
        let location = RcloneClient.Destination(remote: folder.remote, folder: folder.path, fileName: "")
        let encrypted = try place(of: location.encrypted(with: encryption))
        let files = try await listFiles(at: encrypted)
        if files.isEmpty {
            let stored = try await self.files(in: folder)
            guard stored.isEmpty else { throw RcloneClient.Error.unreadableEncryptedFolder }
        }
        return files
    }

    private func listFiles(at place: Place) async throws -> [RcloneClient.RemoteFile] {
        try Task.checkCancellation()
        let job: JobReply = try call("operations/list", ListFilesRequest(fs: place.fs, remote: place.remote))
        let status: ListFilesStatus = try await finishedStatus(of: job)
        if status.success { return status.files }
        if status.error == "directory not found" { return [] }
        throw FileListingFailure(message: status.error)
    }

    func makeFolder(_ folder: RcloneClient.Folder) throws {
        let _: NoReply = try call("operations/mkdir", FolderRequest(folder))
    }

    func deleteFolder(_ folder: RcloneClient.Folder) throws {
        try requireBelowRoot(folder)
        let _: NoReply = try call("operations/purge", Place(entryOf: folder))
    }

    func moveFolder(
        _ folder: RcloneClient.Folder,
        to destination: RcloneClient.Folder
    ) async throws {
        try requireBelowRoot(folder)
        try requireBelowRoot(destination)
        let job: JobReply = try call("sync/move", MoveFolderRequest(from: folder, to: destination))
        let status: JobStatusReply = try await finishedStatus(of: job)
        guard status.success else { throw FolderMoveFailure(message: status.error) }
        try removeIfLeftBehind(folder)
    }

    /// A move the cloud cannot make in place goes file by file, which empties the folder but leaves it.
    private func removeIfLeftBehind(_ folder: RcloneClient.Folder) throws {
        let entry = Place(entryOf: folder)
        let reply: StatReply = try call("operations/stat", entry)
        guard reply.exists else { return }
        let _: NoReply = try call("operations/rmdir", entry)
    }

    private func requireBelowRoot(_ folder: RcloneClient.Folder) throws {
        if folder.isRoot { throw RcloneClient.Error.rootFolderCannotChange }
    }

    func space(on remote: RcloneClient.Remote.Name) throws -> RcloneClient.Space {
        let reply: SpaceReply = try call("operations/about", SpaceRequest(remote))
        return reply.space
    }

    /// Polls `job` until it finishes; a cancelled wait stops the job too.
    private func finishedStatus<Status: JobStatus>(of job: JobReply) async throws -> Status {
        let id = RcloneClient.Transfer.ID(rawValue: job.jobid)
        do {
            while true {
                try await Task.sleep(for: pollInterval)
                let status: Status = try call("job/status", JobRequest(jobid: id.rawValue))
                if status.finished { return status }
            }
        } catch is CancellationError {
            cancel(id)
            throw CancellationError()
        }
    }

    private func initializeLibraryOnce() {
        if isStarted { return }
        RcloneInitialize()
        isStarted = true
    }

    private func follow(
        _ copy: Copy,
        into continuation: AsyncThrowingStream<RcloneClient.Transfer, any Error>.Continuation
    ) async {
        let job: JobReply
        do {
            try Task.checkCancellation()
            job = try call("operations/copyfile", request(for: copy))
        } catch {
            continuation.finish(throwing: error)
            return
        }
        let id = RcloneClient.Transfer.ID(rawValue: job.jobid)
        do {
            try await report(id, into: continuation)
            continuation.finish()
        } catch {
            cancel(id)
            continuation.finish(throwing: error)
        }
    }

    private func request(for copy: Copy) throws -> CopyFileRequest {
        switch copy {
            case let .upload(file, destination):
                try CopyFileRequest(from: Place(file: file), to: place(of: destination))
            case let .download(source, file):
                try CopyFileRequest(from: place(of: source), to: Place(file: file))
        }
    }

    /// Where `destination` is for rclone; an encrypted one is seen through rclone's crypt backend, whose
    /// password rclone takes only obscured.
    private func place(of destination: RcloneClient.Destination) throws -> Place {
        guard let encryption = destination.encryption else { return Place(destination) }
        let reply: ObscureReply = try call("core/obscure", ObscureRequest(clear: encryption.password))
        return Place(destination, encryptedWithObscured: reply.obscured)
    }

    private func report(
        _ job: RcloneClient.Transfer.ID,
        into continuation: AsyncThrowingStream<RcloneClient.Transfer, any Error>.Continuation
    ) async throws {
        while true {
            try await Task.sleep(for: pollInterval)
            let status: JobStatusReply = try call("job/status", JobRequest(jobid: job.rawValue))
            let stats: StatsReply = try call("core/stats", StatsRequest(job: job))
            continuation.yield(
                RcloneClient.Transfer(
                    id: job,
                    sentBytes: stats.bytes,
                    totalBytes: stats.totalBytes,
                    isFinished: status.finished,
                    bytesPerSecond: stats.bytesPerSecond,
                    secondsLeft: stats.secondsLeft
                )
            )
            guard status.finished else { continue }
            guard status.success else { throw RcloneClient.Error.transferFailed(message: status.error) }
            return
        }
    }

    private func call<Reply: Decodable>(
        _ method: String,
        _ input: some Encodable
    ) throws -> Reply {
        let output = try send(method, JSONEncoder().encode(input))
        return try JSONDecoder().decode(Reply.self, from: output)
    }

    private func send(
        _ method: String,
        _ input: Data
    ) throws -> Data {
        guard isStarted else { throw RcloneClient.Error.notStarted }
        let result = method.withCString { methodText in
            String(decoding: input, as: UTF8.self).withCString { inputText in
                RcloneRPC(UnsafeMutablePointer(mutating: methodText), UnsafeMutablePointer(mutating: inputText))
            }
        }
        defer { RcloneFreeString(result.Output) }
        let output = Data(String(cString: result.Output).utf8)
        guard result.Status == succeeded else {
            throw RcloneClient.Error.rpc(status: Int(result.Status), message: message(in: output))
        }
        return output
    }

    private func message(in output: Data) -> String {
        let reply = try? JSONDecoder().decode(ErrorReply.self, from: output)
        return reply?.error ?? String(decoding: output, as: UTF8.self)
    }
}

private struct FileListingFailure: LocalizedError {
    let message: String

    var errorDescription: String? { "Could not list files: \(message)" }
}

private struct FolderMoveFailure: LocalizedError {
    let message: String

    var errorDescription: String? { "Could not move the folder: \(message)" }
}
