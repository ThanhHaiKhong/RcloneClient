import Foundation
import RcloneClient
import Testing

@testable import RcloneClientLive

struct WireTests {
    private func json(_ value: some Encodable) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func theFileListRequestEncodesTheAsyncFlagAndSuppliedPath() throws {
        let body = try json(ListFilesRequest(fs: "drive:", remote: "Vault"))
        let options = try #require(body["opt"] as? [String: Any])

        #expect(body["fs"] as? String == "drive:")
        #expect(body["remote"] as? String == "Vault")
        #expect(body["_async"] as? Bool == true)
        #expect(options["filesOnly"] as? Bool == true)
    }

    @Test func anEmptyLocalCryptFolderHasNoFiles() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "Vault")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let client = RcloneClient.liveValue
        try await client.start(root.appending(path: "rclone.conf"))
        try await client.createRemote(.init(name: "local", kind: .local, parameters: [:]))

        let files = try await client.encryptedFiles(
            .init(remote: "local", path: folder.path),
            .init(password: "TEST-KEY")
        )
        #expect(files.isEmpty)
    }

    @Test func aSuccessfulEmptyListingReturnsNoFiles() throws {
        let response = #"{"finished":true,"success":true,"error":"","output":{"list":[]}}"#
        let status = try JSONDecoder().decode(ListFilesStatus.self, from: Data(response.utf8))

        #expect(status.finished)
        #expect(status.success)
        #expect(status.files.isEmpty)
    }

    @Test func aCopyGoesFromTheFilesFolderToTheRemoteFolderAsAJob() throws {
        let destination = RcloneClient.Destination(remote: "gdrive", folder: "CAPTUREs", fileName: "IMG_0001.HEIC")
        let file = Place(file: URL(fileURLWithPath: "/tmp/up/IMG_0001.HEIC"))
        let request = CopyFileRequest(from: file, to: Place(destination))

        let body = try json(request)

        #expect(body["srcFs"] as? String == "/tmp/up")
        #expect(body["srcRemote"] as? String == "IMG_0001.HEIC")
        #expect(body["dstFs"] as? String == "gdrive:CAPTUREs")
        #expect(body["dstRemote"] as? String == "IMG_0001.HEIC")
        #expect(body["_async"] as? Bool == true)
    }

    @Test func aDownloadCopiesFromTheRemoteFolderToTheLocalFile() throws {
        let source = RcloneClient.Destination(remote: "dropbox", folder: "CAPTUREs", fileName: "a.jpg")
        let request = CopyFileRequest(from: Place(source), to: Place(file: URL(fileURLWithPath: "/tmp/down/a.jpg")))

        let body = try json(request)

        #expect(body["srcFs"] as? String == "dropbox:CAPTUREs")
        #expect(body["srcRemote"] as? String == "a.jpg")
        #expect(body["dstFs"] as? String == "/tmp/down")
        #expect(body["dstRemote"] as? String == "a.jpg")
    }

    @Test func anEncryptedFileGoesThroughACryptRemoteOverItsRemotesRootKeepingFolderNames() {
        let destination = RcloneClient.Destination(remote: "gdrive", folder: "CAPTUREs/Vault", fileName: "a.jpg")

        let place = Place(destination, encryptedWithObscured: "c2VjcmV0")

        #expect(
            place.fs
                == ":crypt,remote='gdrive:',password=c2VjcmV0,directory_name_encryption=false:CAPTUREs/Vault"
        )
        #expect(place.remote == "a.jpg")
    }

    @Test func thePasswordIsObscuredByRcloneBeforeItIsUsed() throws {
        let body = try json(ObscureRequest(clear: "ABCD-EFGH"))

        #expect(body["clear"] as? String == "ABCD-EFGH")
        let reply = try JSONDecoder().decode(ObscureReply.self, from: Data(#"{"obscured":"c2VjcmV0"}"#.utf8))
        #expect(reply.obscured == "c2VjcmV0")
    }

    @Test func anEncryptedDestinationIsTheSameFileWithItsEncryption() {
        let destination = RcloneClient.Destination(remote: "gdrive", folder: "", fileName: "a.jpg")

        let encrypted = destination.encrypted(with: RcloneClient.Encryption(password: "key"))

        #expect(encrypted.encryption == RcloneClient.Encryption(password: "key"))
        #expect(encrypted.fileName == "a.jpg")
        #expect(destination.encryption == nil)
    }

    @Test func aRemoteIsCreatedWithoutQuestionsToTheUser() throws {
        let remote = RcloneClient.Remote(name: "dropbox", kind: .dropbox, parameters: ["token": "{}"])

        let body = try json(CreateRemoteRequest(remote))
        let options = try #require(body["opt"] as? [String: Any])

        #expect(body["name"] as? String == "dropbox")
        #expect(body["type"] as? String == "dropbox")
        #expect(options["nonInteractive"] as? Bool == true)
    }

    @Test func aFinishedCreateAsksNothing() throws {
        let reply = try JSONDecoder().decode(CreateRemoteReply.self, from: Data(#"{"State":"","Option":null}"#.utf8))

        #expect(reply.unansweredQuestion == nil)
    }

    @Test func aCreateThatStillWaitsNamesItsQuestion() throws {
        let waiting = #"{"State":"*oauth","Option":{"Name":"config_change_team_drive","Help":"Shared Drive?"}}"#

        let reply = try JSONDecoder().decode(CreateRemoteReply.self, from: Data(waiting.utf8))

        #expect(reply.unansweredQuestion == "config_change_team_drive")
    }

    @Test func aJobsProgressIsReadFromItsOwnStatsGroup() throws {
        let body = try json(StatsRequest(job: RcloneClient.Transfer.ID(rawValue: 42)))

        #expect(body["group"] as? String == "job/42")
    }

    @Test func aSendingFileGivesItsCurrentSpeedAndTimeLeft() throws {
        let sending = #"""
            {"bytes":50,"totalBytes":100,"speed":10,"eta":9,"transferring":[{"speedAvg":25,"eta":2}]}
            """#

        let reply = try JSONDecoder().decode(StatsReply.self, from: Data(sending.utf8))

        #expect(reply.bytesPerSecond == 25)
        #expect(reply.secondsLeft == 2)
    }

    @Test func withNoFileSendingTheGroupsAverageStands() throws {
        let between = #"{"bytes":100,"totalBytes":100,"speed":10,"eta":null}"#

        let reply = try JSONDecoder().decode(StatsReply.self, from: Data(between.utf8))

        #expect(reply.bytesPerSecond == 10)
        #expect(reply.secondsLeft == nil)
    }

    @Test func aListingAsksForTheFoldersOfOnePlace() throws {
        let parent = RcloneClient.Folder(remote: "gdrive", path: "Photos/2026")

        let body = try json(ListFoldersRequest(parent))
        let options = try #require(body["opt"] as? [String: Any])

        #expect(body["fs"] as? String == "gdrive:")
        #expect(body["remote"] as? String == "Photos/2026")
        #expect(options["dirsOnly"] as? Bool == true)
        #expect(options["recurse"] == nil)
    }

    @Test func aListingKeepsOnlyFoldersByNameUnderTheirParent() throws {
        let listed = #"""
            {"list":[
                {"Name":"b.jpg","IsDir":false},
                {"Name":"Trips","IsDir":true},
                {"Name":"2026 10","IsDir":true},
                {"Name":"2026 9","IsDir":true}
            ]}
            """#
        let parent = RcloneClient.Folder(remote: "dropbox", path: "Photos")

        let folders = try JSONDecoder().decode(ListReply.self, from: Data(listed.utf8)).folders(in: parent)

        #expect(folders.map(\.path) == ["Photos/2026 9", "Photos/2026 10", "Photos/Trips"])
        #expect(folders.map(\.name) == ["2026 9", "2026 10", "Trips"])
    }

    @Test func theRootListsItsFoldersWithoutALeadingSlash() throws {
        let root = RcloneClient.Folder(remote: "gdrive", path: "")

        let folders = try JSONDecoder().decode(
            ListReply.self,
            from: Data(#"{"list":[{"Name":"CAPTUREs","IsDir":true}]}"#.utf8)
        )
        .folders(in: root)

        #expect(root.isRoot)
        #expect(root.name.isEmpty)
        #expect(folders.map(\.path) == ["CAPTUREs"])
    }

    @Test func anEmptyFolderListsNothing() throws {
        let folders = try JSONDecoder().decode(ListReply.self, from: Data(#"{"list":[]}"#.utf8))
            .folders(in: RcloneClient.Folder(remote: "gdrive", path: "CAPTUREs"))

        #expect(folders.isEmpty)
    }

    @Test func aFolderIsMadeAtItsPathOnItsRemote() throws {
        let body = try json(FolderRequest(RcloneClient.Folder(remote: "dropbox", path: "Photos/Trips")))

        #expect(body["fs"] as? String == "dropbox:")
        #expect(body["remote"] as? String == "Photos/Trips")
    }

    @Test func statsBeforeAnyByteHaveNoSpeed() throws {
        let reply = try JSONDecoder().decode(StatsReply.self, from: Data(#"{"bytes":0,"totalBytes":0}"#.utf8))

        #expect(reply.bytesPerSecond == 0)
        #expect(reply.secondsLeft == nil)
    }
}
