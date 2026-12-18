import Foundation
import RcloneClient
import Testing

@testable import RcloneClientLive

struct WireTests {
    private func json(_ value: some Encodable) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func aCopyGoesFromTheFilesFolderToTheRemoteFolderAsAJob() throws {
        let destination = RcloneClient.Destination(remote: "gdrive", folder: "CAPTUREs", fileName: "IMG_0001.HEIC")
        let request = CopyFileRequest(file: URL(fileURLWithPath: "/tmp/up/IMG_0001.HEIC"), destination: destination)

        let body = try json(request)

        #expect(body["srcFs"] as? String == "/tmp/up")
        #expect(body["srcRemote"] as? String == "IMG_0001.HEIC")
        #expect(body["dstFs"] as? String == "gdrive:CAPTUREs")
        #expect(body["dstRemote"] as? String == "IMG_0001.HEIC")
        #expect(body["_async"] as? Bool == true)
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

    @Test func statsBeforeAnyByteHaveNoSpeed() throws {
        let reply = try JSONDecoder().decode(StatsReply.self, from: Data(#"{"bytes":0,"totalBytes":0}"#.utf8))

        #expect(reply.bytesPerSecond == 0)
        #expect(reply.secondsLeft == nil)
    }
}
