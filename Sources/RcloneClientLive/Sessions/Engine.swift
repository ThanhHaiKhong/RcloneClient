import Foundation
import Rclone
import RcloneClient

actor Engine {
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

    nonisolated func upload(
        _ file: URL,
        to destination: RcloneClient.Destination
    ) -> AsyncThrowingStream<RcloneClient.Transfer, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task { await self.follow(file, to: destination, into: continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func cancel(_ transfer: RcloneClient.Transfer.ID) {
        _ = try? call("job/stop", JobRequest(jobid: transfer.rawValue)) as NoReply
    }

    func folders(in parent: RcloneClient.Folder) throws -> [RcloneClient.Folder] {
        let reply: ListReply = try call("operations/list", ListFoldersRequest(parent))
        return reply.folders(in: parent)
    }

    func makeFolder(_ folder: RcloneClient.Folder) throws {
        let _: NoReply = try call("operations/mkdir", FolderRequest(folder))
    }

    private func initializeLibraryOnce() {
        if isStarted { return }
        RcloneInitialize()
        isStarted = true
    }

    private func follow(
        _ file: URL,
        to destination: RcloneClient.Destination,
        into continuation: AsyncThrowingStream<RcloneClient.Transfer, any Error>.Continuation
    ) async {
        let job: JobReply
        do {
            job = try call("operations/copyfile", CopyFileRequest(file: file, destination: destination))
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
