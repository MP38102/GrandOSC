import Foundation

/// Verknuepft Verbindung und Adapter: Aktionen raus, Rueckmeldungen rein.
public actor ConsoleSession {
    public nonisolated let adapter: any ConsoleAdapter
    public nonisolated let connection: ConnectionManager
    public nonisolated let feedback: AsyncStream<ConsoleFeedback>
    private let feedbackContinuation: AsyncStream<ConsoleFeedback>.Continuation
    private var pump: Task<Void, Never>?

    public init(adapter: any ConsoleAdapter, connection: ConnectionManager) {
        self.adapter = adapter
        self.connection = connection
        let (s, c) = AsyncStream<ConsoleFeedback>.makeStream(bufferingPolicy: .bufferingNewest(8192))
        feedback = s
        feedbackContinuation = c
    }

    public func start() async {
        let adapter = adapter
        let cont = feedbackContinuation
        let messages = connection.messages
        pump = Task {
            for await m in messages { cont.yield(adapter.feedback(from: m)) }
        }
        await connection.connect()
    }

    public func stop() async {
        pump?.cancel(); pump = nil
        await connection.disconnect()
    }

    public func perform(_ action: ConsoleAction) async throws {
        for m in try adapter.messages(for: action) {
            try await connection.send(m)
        }
    }
}
