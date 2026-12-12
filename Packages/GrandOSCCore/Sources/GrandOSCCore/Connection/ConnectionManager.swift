import Foundation

/// Verbindet Zustandsautomat und Transport: Aufbau, Backoff-Wiederverbindung, optionale Liveness.
public enum PeerActivity: Equatable, Sendable {
    case never, recent, stale
}

/// Zaehler echter Pakete fuer die Diagnose (inklusive Ping und Keep-alive).
public struct TrafficStats: Equatable, Sendable {
    public var sent = 0
    public var received = 0
    public var lastSentAddress: String?
    public var lastReceivedAddress: String?
    public init() {}
}

public actor ConnectionManager {
    public private(set) var traffic = TrafficStats()
    /// Klartext des letzten Transportfehlers (Port belegt, Adresse unbekannt, Senden gescheitert).
    /// Bleibt waehrend der Wiederholungen stehen, bis die Verbindung wieder steht.
    public private(set) var lastFailure: String?
    public private(set) var state: ConnectionState = .disconnected
    public nonisolated let stateUpdates: AsyncStream<ConnectionState>
    public nonisolated let messages: AsyncStream<OSCMessage>

    private var machine: ConnectionStateMachine
    private let makeTransport: @Sendable () -> any OSCTransport
    private let liveness: LivenessPolicy
    private let handshake: [OSCMessage]
    public private(set) var lastReceivedAt: Date?
    private var pingTask: Task<Void, Never>?
    private var keepAliveTask: Task<Void, Never>?
    private let keepAlive: KeepAlive?
    private let noReplyAfter: TimeInterval
    private let awaitsReply: Bool
    private let stateContinuation: AsyncStream<ConnectionState>.Continuation
    private let messageContinuation: AsyncStream<OSCMessage>.Continuation

    private var transport: (any OSCTransport)?
    private var generation = 0
    private var attemptTask: Task<Void, Never>?
    private var eventTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var livenessTask: Task<Void, Never>?

    /// - Parameters:
    ///   - liveness: Wie erkannt wird, dass das Pult weg ist (siehe `LivenessPolicy`).
    ///   - handshake: Wird nach jedem Transportaufbau gesendet, bevor der Zustand `connected` wird.
    public init(backoff: Backoff = .default,
                liveness: LivenessPolicy = .none,
                handshake: [OSCMessage] = [],
                keepAlive: KeepAlive? = nil,
                noReplyAfter: TimeInterval = 4,
                makeTransport: @escaping @Sendable () -> any OSCTransport) {
        var awaits = false
        if case .ping = liveness { awaits = true }
        awaitsReply = awaits
        self.noReplyAfter = noReplyAfter
        machine = ConnectionStateMachine(backoff: backoff, awaitsReply: awaits)
        self.makeTransport = makeTransport
        self.liveness = liveness
        self.handshake = handshake
        self.keepAlive = keepAlive
        let (s, sc) = AsyncStream<ConnectionState>.makeStream(bufferingPolicy: .bufferingNewest(32))
        stateUpdates = s
        stateContinuation = sc
        let (m, mc) = AsyncStream<OSCMessage>.makeStream(bufferingPolicy: .bufferingNewest(8192))
        messages = m
        messageContinuation = mc
    }

    /// Adapter-getriebene Verbindung: Liveness und Handshake kommen vom Adapter.
    public init(adapter: any ConsoleAdapter, backoff: Backoff = .default, noReplyAfter: TimeInterval = 4,
                makeTransport: @escaping @Sendable () -> any OSCTransport) {
        self.init(backoff: backoff, liveness: adapter.liveness,
                  handshake: adapter.handshakeMessages(), keepAlive: adapter.keepAlive,
                  noReplyAfter: noReplyAfter, makeTransport: makeTransport)
    }

    public func connect() { apply(.connectRequested) }

    /// Anzeige fuer `LivenessPolicy.lastReceived`: kam in letzter Zeit etwas vom Pult?
    public func peerActivity(now: Date = Date()) -> PeerActivity {
        guard let last = lastReceivedAt else { return .never }
        var stale: TimeInterval = 10
        if case .lastReceived(let s) = liveness { stale = s }
        return now.timeIntervalSince(last) <= stale ? .recent : .stale
    }

    public func disconnect() { apply(.disconnectRequested) }

    public func send(_ message: OSCMessage) async throws {
        guard state == .connected, let transport else { throw TransportError.notStarted }
        do {
            try await transport.send(OSCCodec.encode(message))
            countSent(message.address)
        } catch {
            handleTransportFailure(generation: generation, reason: error)
            throw error
        }
    }

    // MARK: Intern

    private func countSent(_ address: String) {
        traffic.sent += 1
        traffic.lastSentAddress = address
    }

    private func apply(_ event: ConnectionEvent) {
        let old = machine.state
        let new = machine.handle(event)
        guard new != old else { return }
        state = new
        if new == .connected || new == .disconnected { lastFailure = nil }
        stateContinuation.yield(new)
        switch new {
        case .disconnected:
            teardown()
        case .connecting:
            beginAttempt()
        case .searching:
            lastReceivedAt = nil
            startPing()
            startKeepAlive()
        case .noReply:
            break
        case .connected:
            if !awaitsReply { lastReceivedAt = nil }
            armLiveness()
            startKeepAlive()
        case .lost(let delay, _):
            teardown()
            scheduleRetry(after: delay)
        }
    }

    private func teardown() {
        generation += 1
        attemptTask?.cancel(); attemptTask = nil
        eventTask?.cancel(); eventTask = nil
        retryTask?.cancel(); retryTask = nil
        livenessTask?.cancel(); livenessTask = nil
        pingTask?.cancel(); pingTask = nil
        keepAliveTask?.cancel(); keepAliveTask = nil
        transport?.stop()
        transport = nil
    }

    private func beginAttempt() {
        generation += 1
        let gen = generation
        let t = makeTransport()
        let hs = handshake
        transport = t
        eventTask = Task { [weak self] in
            for await ev in t.events {
                await self?.handle(ev, generation: gen)
            }
        }
        attemptTask = Task { [weak self] in
            do {
                try await t.start()
                for m in hs { try await t.send(OSCCodec.encode(m)) }
                await self?.transportReady(generation: gen)
            } catch {
                await self?.handleTransportFailure(generation: gen, reason: error)
            }
        }
    }

    private func transportReady(generation gen: Int) {
        guard gen == generation else { return }
        apply(.transportReady)
    }

    private func handle(_ event: TransportEvent, generation gen: Int) {
        guard gen == generation else { return }
        switch event {
        case .failed(let text):
            handleTransportFailure(generation: gen, reason: TransportError.failed(text))
        case .received(let data):
            // Jedes Datagramm zaehlt, auch ein nicht lesbares: Es zeigt, dass etwas ankommt.
            traffic.received += 1
            guard let decoded = try? OSCCodec.decodePacket(data), let last = decoded.last else { return }
            lastReceivedAt = Date()
            traffic.lastReceivedAddress = last.address
            for msg in decoded { messageContinuation.yield(msg) }
            if awaitsReply, state == .searching || state == .noReply { apply(.peerReplied) }
            armLiveness()
        }
    }

    private func handleTransportFailure(generation gen: Int, reason: any Error) {
        guard gen == generation else { return }
        if case TransportError.failed(let text) = reason { lastFailure = text } else { lastFailure = "\(reason)" }
        apply(.transportFailed)
    }

    private func scheduleRetry(after delay: TimeInterval) {
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.retryFired()
        }
    }

    private func retryFired() { apply(.retryTimerFired) }

    private func armLiveness() {
        guard case .silenceIsLoss(let timeout) = liveness, state == .connected else { return }
        livenessTask?.cancel()
        livenessTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            await self?.livenessExpired()
        }
    }

    private func livenessExpired() { apply(.livenessTimeout) }

    /// Sendet die Keep-alive-Nachricht sofort und dann alle `interval` Sekunden.
    private func startKeepAlive() {
        guard let ka = keepAlive, state == .connected else { return }
        let data = OSCCodec.encode(ka.message, omitEmptyTypeTag: ka.omitEmptyTypeTag)
        keepAliveTask?.cancel()
        keepAliveTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let t = await transport else { return }
                if (try? await t.send(data)) != nil { await countSent(ka.message.address) }
                try? await Task.sleep(for: .seconds(ka.interval))
            }
        }
    }

    /// Aktiver Ping ab `searching`: sendet sofort und dann alle `interval` Sekunden. Nach `noReplyAfter` ohne Antwort
    /// wird `noReply` gemeldet (es wird weiter gepingt), nach `timeout` ohne Empfang im Zustand `connected` `lost`.
    private func startPing() {
        guard case .ping(let message, let interval, let timeout) = liveness, state == .searching else { return }
        let started = Date()
        let data = OSCCodec.encode(message)
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let t = await transport else { return }
                if (try? await t.send(data)) != nil { await countSent(message.address) }
                try? await Task.sleep(for: .seconds(interval))
                if Task.isCancelled { return }
                guard await pingTick(started: started, lostAfter: timeout) else { return }
            }
        }
    }

    private func pingTick(started: Date, lostAfter: TimeInterval) -> Bool {
        let now = Date()
        switch state {
        case .searching:
            if now.timeIntervalSince(started) > noReplyAfter { apply(.replyTimeout) }
            return true
        case .noReply:
            return true
        case .connected:
            if now.timeIntervalSince(lastReceivedAt ?? started) > lostAfter {
                apply(.livenessTimeout)
                return false
            }
            return true
        default:
            return false
        }
    }
}
