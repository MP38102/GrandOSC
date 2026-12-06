@preconcurrency import MultipeerConnectivity
import SwiftUI
import GrandOSCCore

/// Lokale Kopplung mehrerer Geraete zu einem Pult (3 iPads, jedes zeigt eine Sektion).
/// Transport: MultipeerConnectivity (Bonjour im lokalen Netz). Die Logik steckt in `PultSyncNode` (Kern, getestet).
@MainActor
@Observable
final class PultLink: NSObject {
    enum Role: Equatable { case off, host, client }

    private(set) var role: Role = .off
    private(set) var node: PultSyncNode?
    private(set) var peerNames: [String] = []
    private(set) var note = ""

    private let myID = String(UUID().uuidString.prefix(6))
    private let serviceType = "grandosc-pult"
    private var section: PultSection = .left
    nonisolated(unsafe) private var session: MCSession?
    nonisolated(unsafe) private var advertiser: MCNearbyServiceAdvertiser?
    nonisolated(unsafe) private var browser: MCNearbyServiceBrowser?
    nonisolated(unsafe) private let peerID: MCPeerID

    override init() {
        peerID = MCPeerID(displayName: String(UUID().uuidString.prefix(6)))
        super.init()
    }

    var sharedPage: Int { node?.state.page ?? 1 }
    var isActive: Bool { role != .off }
    var summary: String {
        switch role {
        case .off: return String(localized: String(localized: String(localized: "Nicht gekoppelt")))
        case .host: return String(localized: "Host, \(peerNames.count) Gerät(e) verbunden")
        case .client: return peerNames.isEmpty ? String(localized: String(localized: String(localized: "Suche Host"))) : String(localized: String(localized: String(localized: "Mit Host verbunden")))
        }
    }

    func start(as role: Role, section: PultSection) {
        stop()
        guard role != .off else { return }
        self.role = role
        self.section = section
        let s = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s
        if role == .host {
            node = PultSyncNode(deviceID: myID, section: section, asHost: true)
            let a = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: serviceType)
            a.delegate = self; a.startAdvertisingPeer(); advertiser = a
            note = String(localized: "Warte auf Geräte")
        } else {
            node = PultSyncNode(deviceID: myID, section: section, hostID: "")
            let b = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
            b.delegate = self; b.startBrowsingForPeers(); browser = b
            note = String(localized: String(localized: String(localized: "Suche Host")))
        }
    }

    func stop() {
        advertiser?.stopAdvertisingPeer(); browser?.stopBrowsingForPeers(); session?.disconnect()
        advertiser = nil; browser = nil; session = nil
        role = .off; node = nil; peerNames = []; note = ""
    }

    /// Seite des Pults wechseln: Host wendet an, Client fragt beim Host an.
    func setPage(_ page: Int) {
        guard var n = node else { return }
        let out = n.localSetPage(page)
        node = n
        send(out)
    }

    private func send(_ messages: [SyncMessage]) {
        guard let session, !session.connectedPeers.isEmpty else { return }
        for m in messages {
            guard let data = try? JSONEncoder().encode(m) else { continue }
            try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
        }
    }

    fileprivate func handle(_ data: Data) {
        guard var n = node, let m = try? JSONDecoder().decode(SyncMessage.self, from: data) else { return }
        if case .rejected(let id, let reason) = m, id == myID { note = reason }
        let out = n.receive(m)
        node = n
        send(out)
    }

    fileprivate func peerChanged(_ names: [String], connected: Bool) {
        peerNames = names
        if connected, role == .client {
            send([.join(deviceID: myID, section: section)])
            note = String(localized: String(localized: String(localized: "Beigetreten")))
        }
    }
}

extension PultLink: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let names = session.connectedPeers.map(\.displayName)
        let connected = state == .connected
        Task { @MainActor in self.peerChanged(names, connected: connected) }
    }
    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in self.handle(data) }
    }
    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension PultLink: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, session)
    }
}

extension PultLink: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard let session else { return }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 15)
    }
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}
