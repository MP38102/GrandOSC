import Testing
import Foundation
@testable import GrandOSCCore

@Test func backoffGrowsAndCaps() {
    let b = Backoff(base: 0.5, factor: 2, maximum: 8)
    #expect(b.delay(afterAttempt: 1) == 0.5)
    #expect(b.delay(afterAttempt: 2) == 1)
    #expect(b.delay(afterAttempt: 3) == 2)
    #expect(b.delay(afterAttempt: 5) == 8)
    #expect(b.delay(afterAttempt: 50) == 8)
    #expect(b.delay(afterAttempt: 0) == 0.5)
}

@Test func machineHappyPath() {
    var m = ConnectionStateMachine()
    #expect(m.state == .disconnected)
    #expect(m.handle(.connectRequested) == .connecting(attempt: 1))
    #expect(m.handle(.transportReady) == .connected)
    #expect(m.handle(.disconnectRequested) == .disconnected)
}

@Test func machineRetriesWithBackoff() {
    var m = ConnectionStateMachine(backoff: Backoff(base: 1, factor: 2, maximum: 4))
    m.handle(.connectRequested)
    #expect(m.handle(.transportFailed) == .lost(retryIn: 1, attempt: 1))
    #expect(m.handle(.retryTimerFired) == .connecting(attempt: 2))
    #expect(m.handle(.transportFailed) == .lost(retryIn: 2, attempt: 2))
    #expect(m.handle(.retryTimerFired) == .connecting(attempt: 3))
    #expect(m.handle(.transportFailed) == .lost(retryIn: 4, attempt: 3))
    #expect(m.handle(.retryTimerFired) == .connecting(attempt: 4))
    #expect(m.handle(.transportFailed) == .lost(retryIn: 4, attempt: 4))
}

@Test func machineLosesConnectedLinkAndRestartsBackoff() {
    var m = ConnectionStateMachine(backoff: Backoff(base: 1, factor: 2, maximum: 4))
    m.handle(.connectRequested); m.handle(.transportReady)
    #expect(m.handle(.livenessTimeout) == .lost(retryIn: 1, attempt: 1))
    m.handle(.retryTimerFired)
    m.handle(.transportReady)
    #expect(m.handle(.transportFailed) == .lost(retryIn: 1, attempt: 1))
}

@Test func machineIgnoresIrrelevantEvents() {
    var m = ConnectionStateMachine()
    #expect(m.handle(.transportReady) == .disconnected)
    #expect(m.handle(.retryTimerFired) == .disconnected)
    m.handle(.connectRequested)
    #expect(m.handle(.connectRequested) == .connecting(attempt: 1))
    #expect(m.handle(.livenessTimeout) == .connecting(attempt: 1))
    #expect(m.handle(.disconnectRequested) == .disconnected)
}

@Test func machineDisconnectCancelsRetry() {
    var m = ConnectionStateMachine()
    m.handle(.connectRequested); m.handle(.transportFailed)
    #expect(m.handle(.disconnectRequested) == .disconnected)
    #expect(m.handle(.retryTimerFired) == .disconnected)
}

@Test func machineAwaitsReplyBeforeConnected() {
    var m = ConnectionStateMachine(awaitsReply: true)
    m.handle(.connectRequested)
    #expect(m.handle(.transportReady) == .searching)
    #expect(m.handle(.replyTimeout) == .noReply)
    #expect(m.handle(.replyTimeout) == .noReply)
    #expect(m.handle(.peerReplied) == .connected)
    #expect(m.handle(.livenessTimeout) == .lost(retryIn: 0.5, attempt: 1))
}

@Test func machineWithoutPingConnectsImmediately() {
    var m = ConnectionStateMachine()
    m.handle(.connectRequested)
    #expect(m.handle(.transportReady) == .connected)
    #expect(m.handle(.replyTimeout) == .connected)
}

@Test func machineSearchingRepliesDirectlyConnected() {
    var m = ConnectionStateMachine(awaitsReply: true)
    m.handle(.connectRequested); m.handle(.transportReady)
    #expect(m.handle(.peerReplied) == .connected)
    #expect(m.handle(.peerReplied) == .connected)
}
