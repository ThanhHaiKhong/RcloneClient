import Foundation

extension RcloneClient {
    public struct Remote: Sendable, Equatable {
        public var name: Name
        public var kind: Kind
        public var parameters: [String: String]

        public init(
            name: Name,
            kind: Kind,
            parameters: [String: String]
        ) {
            self.name = name
            self.kind = kind
            self.parameters = parameters
        }
    }

    /// A file on a remote: where an upload goes, or what a download reads.
    public struct Destination: Sendable, Equatable {
        public var remote: Remote.Name
        public var folder: String
        public var fileName: String
        /// Set when the file is kept encrypted on the remote; nil keeps it as it is.
        public var encryption: Encryption?

        public init(
            remote: Remote.Name,
            folder: String,
            fileName: String
        ) {
            self.remote = remote
            self.folder = folder
            self.fileName = fileName
        }

        /// The same file, kept encrypted under `encryption`.
        public func encrypted(with encryption: Encryption) -> Destination {
            var destination = self
            destination.encryption = encryption
            return destination
        }
    }

    /// rclone's crypt format: the file's contents and name encrypted under `password` and rclone's default
    /// salt, the folders' names kept. The same password reads the file back, here or with rclone anywhere.
    public struct Encryption: Sendable, Equatable {
        public var password: String

        public init(password: String) {
            self.password = password
        }
    }

    /// A folder on a remote, by its path from the remote's root; the root's path is empty.
    public struct Folder: Sendable, Hashable {
        public var remote: Remote.Name
        public var path: String

        public init(
            remote: Remote.Name,
            path: String
        ) {
            self.remote = remote
            self.path = path
        }

        public var name: String {
            path.split(separator: Self.separator).last.map(String.init) ?? ""
        }

        public var isRoot: Bool {
            path.isEmpty
        }

        public func appending(_ name: String) -> Folder {
            Folder(remote: remote, path: isRoot ? name : path + String(Self.separator) + name)
        }

        private static let separator: Character = "/"
    }

    public struct RemoteFile: Sendable, Equatable {
        public let name: String
        public let size: Int64

        public init(
            name: String,
            size: Int64
        ) {
            self.name = name
            self.size = size
        }
    }

    /// A remote's storage in bytes, each figure nil when its cloud does not tell it.
    public struct Space: Sendable, Equatable {
        public var totalBytes: Int64?
        public var usedBytes: Int64?
        public var freeBytes: Int64?
        public var trashedBytes: Int64?

        public init(
            totalBytes: Int64? = nil,
            usedBytes: Int64? = nil,
            freeBytes: Int64? = nil,
            trashedBytes: Int64? = nil
        ) {
            self.totalBytes = totalBytes
            self.usedBytes = usedBytes
            self.freeBytes = freeBytes
            self.trashedBytes = trashedBytes
        }
    }

    public struct Transfer: Sendable, Equatable {
        public var id: ID
        public var sentBytes: Int64
        public var totalBytes: Int64
        public var isFinished: Bool
        /// The current speed, a moving average rclone keeps; 0 before the first bytes go.
        public var bytesPerSecond: Double
        /// rclone's estimate of the time left; nil while it cannot tell.
        public var secondsLeft: Double?

        public init(
            id: ID,
            sentBytes: Int64,
            totalBytes: Int64,
            isFinished: Bool,
            bytesPerSecond: Double = 0,
            secondsLeft: Double? = nil
        ) {
            self.id = id
            self.sentBytes = sentBytes
            self.totalBytes = totalBytes
            self.isFinished = isFinished
            self.bytesPerSecond = bytesPerSecond
            self.secondsLeft = secondsLeft
        }

        public var fractionCompleted: Double {
            guard totalBytes > 0 else { return isFinished ? 1 : 0 }
            return min(Double(sentBytes) / Double(totalBytes), 1)
        }
    }

    public enum Error: Swift.Error, Sendable, Equatable, LocalizedError {
        case notStarted
        case unreadableEncryptedFolder
        case rootFolderCannotChange
        case rpc(status: Int, message: String)
        case unanswered(question: String)
        case transferFailed(message: String)

        public var errorDescription: String? {
            switch self {
                case .unreadableEncryptedFolder:
                    "The folder contains files that cannot be read with this encryption key."
                case .rootFolderCannotChange:
                    "A remote's root folder cannot be deleted or moved."
                case .notStarted:
                    "rclone has not been started."
                case let .rpc(status, message):
                    "rclone answered \(status): \(message)"
                case let .unanswered(question):
                    "rclone still asks \(question) before the remote is complete."
                case let .transferFailed(message):
                    "The transfer failed: \(message)"
            }
        }
    }
}

extension RcloneClient.Remote {
    public struct Name: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
        public var rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public init(stringLiteral value: String) {
            self.init(rawValue: value)
        }
    }

    public struct Kind: RawRepresentable, Hashable, Sendable {
        public var rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let drive = Kind(rawValue: "drive")
        public static let dropbox = Kind(rawValue: "dropbox")
        public static let local = Kind(rawValue: "local")
    }
}

extension RcloneClient.Transfer {
    public struct ID: RawRepresentable, Hashable, Sendable {
        public var rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }
    }
}
