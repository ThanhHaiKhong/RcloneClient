import Foundation
import RcloneClient
import Testing

struct MockTests {
    @Test func theHappyUploadEndsFinishedAndComplete() async throws {
        let destination = RcloneClient.Destination(remote: "gdrive", folder: "CAPTUREs", fileName: "a.jpg")
        var last: RcloneClient.Transfer?

        for try await transfer in RcloneClient.happy.upload(URL(fileURLWithPath: "/tmp/a.jpg"), destination) {
            last = transfer
        }

        let finished = try #require(last)
        #expect(finished.isFinished)
        #expect(finished.fractionCompleted == 1)
    }

    @Test func theHappyCloudHasRoomLeftAndTheNoopCloudTellsNothing() async throws {
        let happy = try await RcloneClient.happy.space("gdrive")
        let noop = try await RcloneClient.noop.space("gdrive")

        #expect(try #require(happy.freeBytes) > 0)
        #expect(noop == RcloneClient.Space())
    }
}
