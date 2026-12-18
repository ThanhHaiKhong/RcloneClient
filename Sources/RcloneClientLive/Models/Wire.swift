import Foundation
import RcloneClient

struct SetPathRequest: Encodable {
    let path: String
}

struct CreateRemoteRequest: Encodable {
    let name: String
    let type: String
    let parameters: [String: String]
    let opt: Options

    struct Options: Encodable {
        let nonInteractive = true
    }

    init(_ remote: RcloneClient.Remote) {
        name = remote.name.rawValue
        type = remote.kind.rawValue
        parameters = remote.parameters
        opt = Options()
    }
}

struct CreateRemoteReply: Decodable {
    let state: String?
    let option: Question?

    struct Question: Decodable {
        let name: String
        let help: String?

        enum CodingKeys: String, CodingKey {
            case name = "Name"
            case help = "Help"
        }
    }

    enum CodingKeys: String, CodingKey {
        case state = "State"
        case option = "Option"
    }

    var unansweredQuestion: String? {
        let isWaiting = !(state ?? "").isEmpty
        guard isWaiting else { return nil }
        return option?.name ?? state
    }
}

struct NameRequest: Encodable {
    let name: String
}

struct NoInput: Encodable {}

struct NoReply: Decodable {}

struct RemotesReply: Decodable {
    let remotes: [String]?
}

struct CopyFileRequest: Encodable {
    let srcFs: String
    let srcRemote: String
    let dstFs: String
    let dstRemote: String
    let isAsync = true

    enum CodingKeys: String, CodingKey {
        case srcFs, srcRemote, dstFs, dstRemote
        case isAsync = "_async"
    }

    init(
        file: URL,
        destination: RcloneClient.Destination
    ) {
        srcFs = file.deletingLastPathComponent().path
        srcRemote = file.lastPathComponent
        dstFs = "\(destination.remote.rawValue):\(destination.folder)"
        dstRemote = destination.fileName
    }
}

struct JobReply: Decodable {
    let jobid: Int
}

struct JobRequest: Encodable {
    let jobid: Int
}

struct JobStatusReply: Decodable {
    let finished: Bool
    let success: Bool
    let error: String
}

struct StatsRequest: Encodable {
    let group: String

    init(job: RcloneClient.Transfer.ID) {
        group = "job/\(job.rawValue)"
    }
}

struct StatsReply: Decodable {
    let bytes: Int64
    let totalBytes: Int64
    let speed: Double?
    let eta: Double?
    let transferring: [Active]?

    struct Active: Decodable {
        let speedAvg: Double?
        let eta: Double?
    }

    /// The file's current speed while it is sending, else the group's average.
    var bytesPerSecond: Double {
        transferring?.first?.speedAvg ?? speed ?? 0
    }

    var secondsLeft: Double? {
        transferring?.first?.eta ?? eta
    }
}

struct FolderRequest: Encodable {
    let fs: String
    let remote: String

    init(_ folder: RcloneClient.Folder) {
        fs = folder.remote.rawValue + ":"
        remote = folder.path
    }
}

struct ListFoldersRequest: Encodable {
    let fs: String
    let remote: String
    let opt = Options()

    struct Options: Encodable {
        let dirsOnly = true
        let noModTime = true
        let noMimeType = true
    }

    init(_ parent: RcloneClient.Folder) {
        let folder = FolderRequest(parent)
        fs = folder.fs
        remote = folder.remote
    }
}

struct ListReply: Decodable {
    let list: [Entry]

    struct Entry: Decodable {
        let name: String
        let isDirectory: Bool

        enum CodingKeys: String, CodingKey {
            case name = "Name"
            case isDirectory = "IsDir"
        }
    }

    func folders(in parent: RcloneClient.Folder) -> [RcloneClient.Folder] {
        list.filter(\.isDirectory)
            .map(\.name)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map(parent.appending)
    }
}

struct ErrorReply: Decodable {
    let error: String
}
