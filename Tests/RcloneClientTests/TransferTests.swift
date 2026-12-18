import RcloneClient
import Testing

struct TransferTests {
    private func transfer(
        sent: Int64,
        total: Int64,
        isFinished: Bool = false
    ) -> RcloneClient.Transfer {
        RcloneClient.Transfer(
            id: RcloneClient.Transfer.ID(rawValue: 1),
            sentBytes: sent,
            totalBytes: total,
            isFinished: isFinished
        )
    }

    @Test func aTransferWithNoSizeYetHasNotStarted() {
        #expect(transfer(sent: 0, total: 0).fractionCompleted == 0)
    }

    @Test func aFinishedTransferWithNoSizeIsComplete() {
        #expect(transfer(sent: 0, total: 0, isFinished: true).fractionCompleted == 1)
    }

    @Test func halfTheBytesIsHalfway() {
        #expect(transfer(sent: 50, total: 100).fractionCompleted == 0.5)
    }

    @Test func moreBytesThanTheTotalStopsAtComplete() {
        #expect(transfer(sent: 120, total: 100).fractionCompleted == 1)
    }
}
