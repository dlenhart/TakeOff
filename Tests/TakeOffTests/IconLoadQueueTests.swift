import Testing
import TakeOffCore
@testable import TakeOff

struct IconLoadQueueTests {
    private func identity(_ name: String) -> ApplicationIdentity {
        ApplicationIdentity(bundleIdentifier: "test.\(name)", path: "/Apps/\(name).app")
    }

    @Test func replacingThePreparedPartDropsRepeatsAndIdentitiesAlreadyWaitingOnDemand() {
        var queue = IconLoadQueue()
        queue.enqueueOnDemand(identity("z"))
        queue.replacePrepared(with: ["a", "a", "z", "b", "a"].map(identity))
        #expect(queue.identities == ["z", "a", "b"].map(identity))
    }

    @Test func onDemandItemsComeFirstAndMoveUpFromTheBulkPart() {
        var queue = IconLoadQueue()
        queue.replacePrepared(with: ["a", "b", "c"].map(identity))
        queue.enqueueOnDemand(identity("c"))
        #expect(queue.identities == ["c", "a", "b"].map(identity))
        #expect(queue.removeNext()?.identity == identity("c"))
        #expect(queue.removeNext()?.isOnDemand == false)
    }
}
