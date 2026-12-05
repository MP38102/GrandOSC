import Foundation

/// Verbindet Zustandsautomat und Transport: Aufbau, Backoff-Wiederverbindung, optionale Liveness.
public actor ConnectionManager {
    public private(set) var state: ConnectionState = .disconnected
    public nonisolated let stateUpdates: AsyncStream<ConnectionState>
    public nonisolated let messages: AsyncStream<OSCMessage>

    private var machine: ConnectionStateMachine
    private let makeTransport: @Sendable () -> any OSCTransport
    private let livenessTimeout: TimeInterval?
    private let stateContinuation: AsyncStream<ConnectionState>.Continuation
    private let messageContinuation: AsyncStream<OSCMessage>.Continuation

    private var transport: (any OSCTransport)?
    private var generation = 0
    private var attemptTask: Task<Void, Never>?
    private var eventTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var livenessTask: Task<Void, Never>?

    /// - Parameter livenessTimeout: Wenn gesetzt und im Zustand `connected` so lange nichts
    ///   vom Pult kommt, wechselt der Zustand auf `lost`. Ohne Wert gilt `connected` nur als "Transport bereit".
    public init(backoff: Backoff = .default,
                livenessTimeout: TimeInterval? = nil,
                makeTransport: @escaping @Sendable () -> any OSCTransport) {
        machine = ConnectionStateMachine(backoff: backoff)
        self.makeTransport = makeTransport
        self.livenessTimeout = livenessTimeout
        let (s, sc) = AsyncStream<ConnectionState>.makeStream(bufferingPolicy: .bufferingNewest(32))
        stateUpdates = s
        stateContinuation = sc
        let (m, mc) = AsyncStream<OSCMessage>.makeStream(bufferingPolicy: .bufferingNewest(512))
        messages = m
        messageContinuation = mc
    }

    public func connect() { apply(.connectRequested) }

    public func disconnect() { apply(.disconnectRequested) }

    public func send(_ message: OSCMessage) async throws {
        guard state == .connected, let transport else { throw TransportError.notStarted }
        do {
            try await transport.send(OSCCodec.encode(message))
        } catch {
            handleTransportFailure(generation: generation)
            throw error
        }
    }

    // MARK: Intern

    private func apply(_ event: ConnectionEvent) {
        let old = machine.state
        let new = machine.handle(event)
        guard new != old else { return }
        state = new
        stateContinuation.yield(new)
        switch new {
        case .disconnected:
            teardown()
        case .connecting:
            beginAttempt()
        case .connected:
            armLiveness()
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
        transport?.stop()
        transport = nil
    }

    private func beginAttempt() {
        generation += 1
        let gen = generation
        let t = makeTransport()
        transport = t
        eventTask = Task { [weak self] in
            for await ev in t.events {
                await self?.handle(ev, generation: gen)
            }
        }
        attemptTask = Task { [weak self] in
            do {
                try await t.start()
                await self?.transportReady(generation: gen)
            } catch {
                await self?.handleTransportFailure(generation: gen)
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
        case .failed:
            handleTransportFailure(generation: gen)
        case .received(let data):
            if let msg = try? OSCCodec.decode(data) {
                messageContinuation.yield(msg)
            }
            armLiveness()
        }
    }

    private func handleTransportFailure(generation gen: Int) {
        guard gen == generation else { return }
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
        guard let timeout = livenessTimeout, state == .connected else { return }
        livenessTask?.cancel()
        livenessTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            await self?.livenessExpired()
        }
    }

    private func livenessExpired() { apply(.livenessTimeout) }
}
