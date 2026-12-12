import Foundation

/// Verknuepft Verbindung und Adapter: Aktionen raus, Rueckmeldungen rein.
public actor ConsoleSession {
    public nonisolated let adapter: any ConsoleAdapter
    public nonisolated let connection: ConnectionManager
    public nonisolated let feedback: AsyncStream<ConsoleFeedback>
    private let feedbackContinuation: AsyncStream<ConsoleFeedback>.Continuation
    private var pump: Task<Void, Never>?
    private let queue: AsyncStream<Job>.Continuation
    private let jobs: AsyncStream<Job>
    private var sender: Task<Void, Never>?
    private typealias Job = (action: ConsoleAction, onError: @Sendable (any Error) -> Void)

    public init(adapter: any ConsoleAdapter, connection: ConnectionManager) {
        self.adapter = adapter
        self.connection = connection
        let (s, c) = AsyncStream<ConsoleFeedback>.makeStream(bufferingPolicy: .bufferingNewest(8192))
        feedback = s
        feedbackContinuation = c
        (jobs, queue) = AsyncStream<Job>.makeStream()
    }

    public func start() async {
        let adapter = adapter
        let cont = feedbackContinuation
        let messages = connection.messages
        pump = Task {
            for await m in messages { cont.yield(adapter.feedback(from: m)) }
        }
        let jobs = jobs
        sender = Task { [weak self] in
            for await job in jobs {
                do { try await self?.perform(job.action) } catch { job.onError(error) }
            }
        }
        await connection.connect()
    }

    /// Reiht eine Aktion ein. Alle werden in Aufrufreihenfolge gesendet, damit Loslassen nie vor Druecken ankommt.
    public nonisolated func submit(_ action: ConsoleAction, onError: @escaping @Sendable (any Error) -> Void = { _ in }) {
        queue.yield((action, onError))
    }

    public func stop() async {
        pump?.cancel(); pump = nil
        queue.finish(); sender?.cancel(); sender = nil
        await connection.disconnect()
    }

    public func perform(_ action: ConsoleAction) async throws {
        for m in try adapter.messages(for: action) {
            try await connection.send(m)
        }
    }
}
