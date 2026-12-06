import Testing
@testable import GrandOSCCore

@Suite struct PultSectionsTests {
    private func trio() -> (PultSyncNode, PultSyncNode, PultSyncNode) {
        (PultSyncNode(deviceID: "A", section: .left, asHost: true),
         PultSyncNode(deviceID: "B", section: .middle, hostID: "A"),
         PultSyncNode(deviceID: "C", section: .right, hostID: "A"))
    }

    private func deliver(_ msgs: [SyncMessage], to nodes: inout [PultSyncNode]) {
        for m in msgs { for i in nodes.indices { _ = nodes[i].receive(m) } }
    }

    @Test func sectionsCoverTheConsoleWithoutOverlap() {
        let l = PultSection.left.viewport.columns, m = PultSection.middle.viewport.columns
        #expect(l.upperBound == m.lowerBound)
        #expect(m.upperBound == 132)
        #expect(PultSection.right.viewport.pageName == "Programmer")
    }

    @Test func joinAssignsSectionsAndRejectsDuplicates() {
        var (a, _, _) = trio()
        let ok = a.receive(.join(deviceID: "B", section: .middle))
        guard case .state(let s)? = ok.first else { Issue.record("kein State"); return }
        #expect(s.assignments["B"] == .middle && s.revision == 1)
        let dup = a.receive(.join(deviceID: "C", section: .middle))
        #expect(dup == [.rejected(deviceID: "C", reason: "Sektion bereits von B belegt")])
        #expect(a.state.assignments["C"] == nil)
    }

    @Test func pageChangeFromAnyDeviceReachesAllViaHost() {
        let (a, b, c) = trio()
        var nodes = [a, b, c]
        deliver(nodes[0].receive(.join(deviceID: "B", section: .middle)), to: &nodes)
        deliver(nodes[0].receive(.join(deviceID: "C", section: .right)), to: &nodes)
        let request = nodes[1].localSetPage(4)
        #expect(request == [.requestPage(deviceID: "B", page: 4)])
        let answer = request.flatMap { nodes[0].receive($0) }
        deliver(answer, to: &nodes)
        #expect(nodes.map(\.state.page) == [4, 4, 4])
        #expect(Set(nodes.map(\.state.revision)).count == 1)
    }

    @Test func staleOrForeignChangesAreIgnored() {
        var (a, b, _) = trio()
        _ = a.receive(.join(deviceID: "B", section: .middle))
        let fresh = SharedPultState(revision: 5, hostID: "A", page: 3, assignments: ["A": .left])
        _ = b.receive(.state(fresh))
        _ = b.receive(.state(SharedPultState(revision: 2, hostID: "A", page: 9)))
        #expect(b.state.page == 3)
        // Unbekanntes Geraet darf die Seite nicht aendern, ebensowenig ungueltige Seiten.
        #expect(a.receive(.requestPage(deviceID: "X", page: 7)).isEmpty)
        #expect(a.localSetPage(0).isEmpty)
        #expect(a.state.page == 1)
    }

    @Test func nonHostNeverMutatesOnItsOwn() {
        var (_, b, _) = trio()
        _ = b.localSetPage(8)
        #expect(b.state.page == 1)
        #expect(b.receive(.join(deviceID: "Z", section: .left)).isEmpty)
    }
}

import Testing
@testable import GrandOSCCore

@Suite struct SharedPageTargetTests {
    @Test func gemeinsamePageGiltFuerFaderUndTasten() {
        #expect(WidgetTarget.fader(page: 1, number: 201).onSharedPage(4) == .fader(page: 4, number: 201))
        #expect(WidgetTarget.key(page: 1, number: 101).onSharedPage(4) == .key(page: 4, number: 101))
    }
    @Test func masterUndBenannteZieleBleiben() {
        #expect(WidgetTarget.fader(page: 0, number: 1).onSharedPage(4) == .fader(page: 0, number: 1))
        #expect(WidgetTarget.namedKey("go_0").onSharedPage(4) == .namedKey("go_0"))
        #expect(WidgetTarget.key(page: 1, number: 5).onSharedPage(nil) == .key(page: 1, number: 5))
    }
}
