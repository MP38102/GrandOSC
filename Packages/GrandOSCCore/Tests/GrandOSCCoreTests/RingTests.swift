import Testing
@testable import GrandOSCCore

@Suite struct RingTests {
    @Test func ringFraction() {
        #expect(KnobMath.ringFraction(steps: 0, perRevolution: 30) == 0)
        #expect(KnobMath.ringFraction(steps: 15, perRevolution: 30) == 0.5)
        #expect(KnobMath.ringFraction(steps: 30, perRevolution: 30) == 0)
        #expect(KnobMath.ringFraction(steps: -3, perRevolution: 30) == 0.9)
        #expect(KnobMath.ringFraction(steps: 5, perRevolution: 0) == 0)
    }

    @Test func jogStepsFromAngle() {
        let step = 12.0 * .pi / 180
        // Eine Vierteldrehung = 7 Rasten (zur Null hin gerundet), danach nur der Rest.
        let first = KnobMath.newSteps(totalAngle: .pi / 2, stepAngle: step, alreadySent: 0)
        #expect(first == 7)
        #expect(KnobMath.newSteps(totalAngle: .pi / 2, stepAngle: step, alreadySent: first) == 0)
        #expect(KnobMath.newSteps(totalAngle: -.pi / 2, stepAngle: step, alreadySent: 0) == -7)
    }
}
