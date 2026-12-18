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
}
