import Foundation
import Testing
@testable import GrandOSCCore

private func bundle(_ parts: [Data]) -> Data {
    var d = Data("#bundle\0".utf8) + Data(repeating: 0, count: 8)
    for p in parts {
        let n = UInt32(p.count)
        d += Data([UInt8(n >> 24), UInt8(n >> 16 & 0xFF), UInt8(n >> 8 & 0xFF), UInt8(n & 0xFF)]) + p
    }
    return d
}

@Test func oscBundlesAreUnpacked() throws {
    let a = OSCMessage("/a", [.int(1)]), b = OSCMessage("/b", [.string("x")])
    let nested = bundle([OSCCodec.encode(a), bundle([OSCCodec.encode(b)])])
    #expect(try OSCCodec.decodePacket(nested) == [a, b])
    #expect(try OSCCodec.decodePacket(OSCCodec.encode(a)) == [a])
    #expect(throws: OSCError.malformed) { try OSCCodec.decodePacket(bundle([Data([1, 2])]).dropLast()) }
}

@Test func busyPortIsReportedAndFreedAfterStop() async throws {
    let port = UInt16.random(in: 40000...60000)
    let first = SharedPortUDPTransport(host: "127.0.0.1", port: 9, localPort: port)
    try await first.start()
    let manager = ConnectionManager { SharedPortUDPTransport(host: "127.0.0.1", port: 9, localPort: port) }
    await manager.connect()
    var failure: String?
    for _ in 0..<100 where failure == nil {
        try await Task.sleep(for: .milliseconds(20))
        failure = await manager.lastFailure
    }
    #expect(failure?.contains("Port \(port) ist belegt") == true)
    await manager.disconnect()
    first.stop()
    let again = SharedPortUDPTransport(host: "127.0.0.1", port: 9, localPort: port)
    try await again.start()
    again.stop()
}

@Test func submittedActionsKeepTheirOrder() async throws {
    let server = MockConsoleServer(kind: .udp, responder: { _ in [] })
    let port = try await server.start()
    let adapter = ChimpAdapter(profile: ChimpProfile(variant: ChimpVariant(ping: .off)))
    let manager = ConnectionManager(adapter: adapter) { UDPTransport(host: "127.0.0.1", port: port) }
    let session = ConsoleSession(adapter: adapter, connection: manager)
    await session.start()
    for _ in 0..<100 {
        if await manager.state == .connected { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    for i in 0..<20 {
        session.submit(.namedKey(name: "programmer/keypad/\(i % 10)", pressed: true))
        session.submit(.namedKey(name: "programmer/keypad/\(i % 10)", pressed: false))
    }
    for _ in 0..<100 {
        if await server.received.count >= 40 { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    let got = await server.received.map(\.address)
    #expect(got == (0..<20).flatMap { Array(repeating: "/chimp/programmer/keypad/\($0 % 10)", count: 2) })
    await session.stop()
    await server.stop()
}

@Test func subnetHint() {
    let own = [LocalNetwork.Interface(address: "192.168.0.20", netmask: "255.255.255.0")]
    #expect(LocalNetwork.reachesDirectly("192.168.0.10", from: own) == true)
    #expect(LocalNetwork.reachesDirectly("2.0.0.1", from: own) == false)
    #expect(LocalNetwork.reachesDirectly("pult.local", from: own) == nil)
    #expect(LocalNetwork.reachesDirectly("127.0.0.1", from: own) == true)
}
