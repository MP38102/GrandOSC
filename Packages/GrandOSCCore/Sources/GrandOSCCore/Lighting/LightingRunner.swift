import Foundation

/// Haelt die Engine, laeuft mit fester Rate und gibt Frames an die Ausgaben. Die Uhr ist `ContinuousClock`.
public actor LightingRunner {
    public private(set) var engine: LightingEngine
    public private(set) var latest = DMXFrame()
    private var outputs: [any DMXOutput] = []
    private var task: Task<Void, Never>?
    private let origin = ContinuousClock.now
    public let rate: Double

    public init(engine: LightingEngine, rate: Double = 40) {
        self.engine = engine
        self.rate = rate
    }

    public var now: Double {
        let d = ContinuousClock.now - origin
        return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    public func setOutputs(_ o: [any DMXOutput]) { outputs = o }

    public func mutate(_ change: @Sendable (inout LightingEngine, Double) -> Void) {
        change(&engine, now)
    }

    public func start() {
        guard task == nil else { return }
        let ms = Int(1000 / rate)
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(for: .milliseconds(ms))
            }
        }
    }

    public func stop() async {
        task?.cancel()
        task = nil
        for o in outputs { await o.stop() }
    }

    func tick() async {
        let t = now
        latest = engine.render(at: t)
        for o in outputs { await o.send(latest) }
    }
}
