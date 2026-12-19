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
        from source: Place,
        to destination: Place
    ) {
        srcFs = source.fs
        srcRemote = source.remote
        dstFs = destination.fs
        dstRemote = destination.remote
    }
}

/// One end of a copy, or a file or folder to list or delete: the file system rclone opens, and the path inside it.
struct Place: Equatable, Encodable {
    let fs: String
    let remote: String

    init(file: URL) {
        fs = file.deletingLastPathComponent().path
        remote = file.lastPathComponent
    }

    init(_ destination: RcloneClient.Destination) {
        fs = "\(destination.remote.rawValue):\(destination.folder)"
        remote = destination.fileName
    }

    init(_ folder: RcloneClient.Folder) {
        fs = "\(folder.remote.rawValue):\(folder.path)"
        remote = ""
    }

    /// `folder` as an entry of its parent folder, which keeps a leading slash in the parent's path; rclone
    /// drops it from a `remote`, so a folder named by its full path there is looked for in the wrong place.
    init(entryOf folder: RcloneClient.Folder) {
        let parent = (folder.path as NSString).deletingLastPathComponent
        fs = "\(folder.remote.rawValue):\(parent)"
        remote = folder.name
    }

    /// `destination` through an on-the-fly crypt remote over its remote's root, so the folders on the way
    /// keep their names and only the file is encrypted. The remote is quoted because it ends in a colon.
    init(
        _ destination: RcloneClient.Destination,
        encryptedWithObscured password: String
    ) {
        let crypt =
            ":crypt,remote='\(destination.remote.rawValue):',password=\(password),directory_name_encryption=false"
        fs = "\(crypt):\(destination.folder)"
        remote = destination.fileName
    }
}

struct ObscureRequest: Encodable {
    let clear: String
}

struct ObscureReply: Decodable {
    let obscured: String
}

struct JobReply: Decodable {
    let jobid: Int
}

struct JobRequest: Encodable {
    let jobid: Int
}

/// What `job/status` says of a job, whatever else its reply carries.
protocol JobStatus: Decodable {
    var finished: Bool { get }
}

struct JobStatusReply: JobStatus {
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

struct ListFilesRequest: Encodable {
    let fs: String
    let remote: String
    let opt = Options()
    let isAsync = true

    struct Options: Encodable {
        let filesOnly = true
        let noModTime = true
        let noMimeType = true
    }

    enum CodingKeys: String, CodingKey {
        case fs, remote, opt
        case isAsync = "_async"
    }
}

struct ListFilesStatus: JobStatus {
    let finished: Bool
    let success: Bool
    let error: String
    let output: Output?

    struct Output: Decodable {
        let list: [Entry]?
    }

    struct Entry: Decodable {
        let name: String
        let size: Int64

        enum CodingKeys: String, CodingKey {
            case name = "Name"
            case size = "Size"
        }
    }

    var files: [RcloneClient.RemoteFile] {
        (output?.list ?? []).map { .init(name: $0.name, size: $0.size) }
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

struct MoveFolderRequest: Encodable {
    let srcFs: String
    let dstFs: String
    let deleteEmptySrcDirs = true
    let isAsync = true

    enum CodingKeys: String, CodingKey {
        case srcFs, dstFs, deleteEmptySrcDirs
        case isAsync = "_async"
    }

    init(
        from source: RcloneClient.Folder,
        to destination: RcloneClient.Folder
    ) {
        srcFs = Place(source).fs
        dstFs = Place(destination).fs
    }
}

struct StatReply: Decodable {
    let item: Item?

    struct Item: Decodable {}

    var exists: Bool {
        item != nil
    }
}

struct SpaceRequest: Encodable {
    let fs: String

    init(_ remote: RcloneClient.Remote.Name) {
        fs = remote.rawValue + ":"
    }
}

struct SpaceReply: Decodable {
    let total: Int64?
    let used: Int64?
    let free: Int64?
    let trashed: Int64?

    var space: RcloneClient.Space {
        .init(totalBytes: total, usedBytes: used, freeBytes: free, trashedBytes: trashed)
    }
}

struct ErrorReply: Decodable {
    let error: String
}
