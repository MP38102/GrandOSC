import Foundation
#if canImport(CoreMIDI)
import CoreMIDI

public enum MIDIError: Error, Equatable, Sendable {
    case coreMIDI(Int32, String)
}

/// Duenner CoreMIDI-Wrapper (MIDI 1.0 ueber UMP). Eingang: alle vorhandenen Quellen plus ein virtuelles Ziel
/// "<name>", an das andere Programme senden koennen. Ausgang: eine virtuelle Quelle "<name>" und, wenn
/// `sendToDevices` gesetzt ist, zusaetzlich alle Ziele. Eigene virtuelle Endpunkte werden nie zurueckgefuehrt.
/// Ohne Hardware ist nur das virtuelle Loopback testbar. USB-Controller sind nicht getestet.
public final class MIDIManager: @unchecked Sendable {
    public let incoming: AsyncStream<MIDIMessage>
    private let continuation: AsyncStream<MIDIMessage>.Continuation
    public let name: String

    private let lock = NSLock()
    private var client = MIDIClientRef()
    private var inPort = MIDIPortRef()
    private var outPort = MIDIPortRef()
    private var virtualSource = MIDIEndpointRef()
    private var virtualDest = MIDIEndpointRef()
    private var connected = Set<MIDIEndpointRef>()
    private var started = false
    private var _sendToDevices = false

    public var sendToDevices: Bool {
        get { lock.withLock { _sendToDevices } }
        set { lock.withLock { _sendToDevices = newValue } }
    }

    public init(name: String = "GrandOSC") {
        self.name = name
        let (s, c) = AsyncStream<MIDIMessage>.makeStream(bufferingPolicy: .bufferingNewest(256))
        incoming = s
        continuation = c
    }

    deinit { stop() }

    private func check(_ status: OSStatus, _ what: String) throws {
        if status != noErr { throw MIDIError.coreMIDI(status, what) }
    }

    public func start() throws {
        lock.lock(); defer { lock.unlock() }
        guard !started else { return }
        let cont = continuation
        try check(MIDIClientCreateWithBlock(name as CFString, &client) { [weak self] _ in
            self?.connectSources()
        }, "Client")
        let handler: MIDIReceiveBlock = { list, _ in
            for packet in list.unsafeSequence() {
                let n = min(Int(packet.pointee.wordCount), 64)
                withUnsafeBytes(of: packet.pointee.words) { raw in
                    let words = Array(raw.bindMemory(to: UInt32.self).prefix(n))
                    for m in MIDIMessage.parse(umpWords: words) { cont.yield(m) }
                }
            }
        }
        try check(MIDIInputPortCreateWithProtocol(client, "\(name) In" as CFString, ._1_0, &inPort, handler), "Eingangsport")
        try check(MIDIOutputPortCreate(client, "\(name) Out" as CFString, &outPort), "Ausgangsport")
        try check(MIDIDestinationCreateWithProtocol(client, name as CFString, ._1_0, &virtualDest, handler), "virtuelles Ziel")
        try check(MIDISourceCreateWithProtocol(client, name as CFString, ._1_0, &virtualSource), "virtuelle Quelle")
        started = true
        connectSourcesLocked()
    }

    public func stop() {
        lock.lock(); defer { lock.unlock() }
        guard started else { return }
        started = false
        if virtualSource != 0 { MIDIEndpointDispose(virtualSource) }
        if virtualDest != 0 { MIDIEndpointDispose(virtualDest) }
        if client != 0 { MIDIClientDispose(client) }
        virtualSource = 0; virtualDest = 0; client = 0; inPort = 0; outPort = 0
        connected.removeAll()
    }

    private func connectSources() {
        lock.lock(); defer { lock.unlock() }
        if started { connectSourcesLocked() }
    }

    private func connectSourcesLocked() {
        var present = Set<MIDIEndpointRef>()
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            guard src != 0, src != virtualSource else { continue }
            present.insert(src)
            if !connected.contains(src), MIDIPortConnectSource(inPort, src, nil) == noErr { connected.insert(src) }
        }
        connected.formIntersection(present)
    }

    /// Namen der verbundenen Eingangsquellen (ohne die eigene virtuelle).
    public var sourceNames: [String] {
        (0..<MIDIGetNumberOfSources()).compactMap { i in
            let s = MIDIGetSource(i)
            guard s != 0, s != lock.withLock({ virtualSource }) else { return nil }
            return Self.displayName(of: s)
        }
    }

    public var destinationNames: [String] {
        (0..<MIDIGetNumberOfDestinations()).compactMap { i in
            let d = MIDIGetDestination(i)
            guard d != 0, d != lock.withLock({ virtualDest }) else { return nil }
            return Self.displayName(of: d)
        }
    }

    private static func displayName(of e: MIDIEndpointRef) -> String {
        var cf: Unmanaged<CFString>?
        MIDIObjectGetStringProperty(e, kMIDIPropertyDisplayName, &cf)
        return (cf?.takeRetainedValue() as String?) ?? "MIDI"
    }

    /// Sendet an die virtuelle Quelle und, falls `sendToDevices`, an alle Ziele ausser dem eigenen.
    public func send(_ message: MIDIMessage) {
        let (src, dest, out, toDevices, running) = lock.withLock { (virtualSource, virtualDest, outPort, _sendToDevices, started) }
        guard running else { return }
        var buffer = [UInt8](repeating: 0, count: 256)
        buffer.withUnsafeMutableBytes { raw in
            let list = raw.baseAddress!.assumingMemoryBound(to: MIDIEventList.self)
            var packet = MIDIEventListInit(list, ._1_0)
            var word = message.umpWord
            packet = MIDIEventListAdd(list, 256, packet, 0, 1, &word)
            MIDIReceivedEventList(src, list)
            if toDevices {
                for i in 0..<MIDIGetNumberOfDestinations() {
                    let d = MIDIGetDestination(i)
                    if d != 0, d != dest { MIDISendEventList(out, d, list) }
                }
            }
        }
    }
}
#endif
