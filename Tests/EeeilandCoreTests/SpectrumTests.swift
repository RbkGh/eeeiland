import Testing
import Foundation
@testable import EeeilandCore

func sine(_ hz: Double, amplitude: Float = 1, rate: Double = 48_000, count: Int = 1024) -> [Float] {
    (0..<count).map { amplitude * Float(sin(2 * .pi * hz * Double($0) / rate)) }
}

struct SpectrumTests {
    let a = SpectrumAnalyzer(sampleRate: 48_000)
    @Test func edges() {
        #expect(a.bandEdges.count == 5)
        #expect(abs(a.bandEdges[0] - 60) < 1e-9 && abs(a.bandEdges[4] - 12_000) < 1e-6)
        #expect(abs(a.bandEdges[2] - 848.5) < 0.5)
    }
    @Test func silenceGivesZeros() { #expect(a.bands([Float](repeating: 0, count: 1024)) == [0, 0, 0, 0]) }
    @Test func oneKilohertzLandsInBandTwo() {
        let b = a.bands(sine(1_000))
        #expect(b[2] > 0.8); #expect(b[2] == b.max())
    }
    @Test func twoSinesLightOuterBands() {
        let s = zip(sine(100, amplitude: 0.5), sine(5_000, amplitude: 0.5)).map { $0 + $1 }
        let b = a.bands(s)
        #expect(min(b[0], b[3]) > max(b[1], b[2]))
    }
    @Test func levelsAreFinite() {
        let b = a.bands([Float](repeating: .greatestFiniteMagnitude, count: 1024))
        #expect(b.allSatisfy { $0.isFinite && (0...1).contains($0) })
    }
}

struct BandSmootherTests {
    @Test func attackAndDecay() {
        var s = BandSmoother(bandCount: 1)
        #expect(abs(s.update([1])[0] - 0.6) < 1e-9)
        #expect(abs(s.update([0])[0] - 0.51) < 1e-9)   // 0.6 - 0.6*0.15
    }
}
