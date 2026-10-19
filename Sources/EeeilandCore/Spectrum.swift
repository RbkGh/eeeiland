import Foundation
import Accelerate

/// Reduces a block of audio samples to a few log-spaced band levels in 0...1.
/// Not Sendable: owned and used by a single queue (scratch buffers are reused).
public final class SpectrumAnalyzer {
    public let bandEdges: [Double]
    private let fftSize: Int
    private let bandCount: Int
    private let window: [Float]
    private let normalization: Float
    private let bandBins: [Range<Int>]
    private let fft: vDSP.FFT<DSPSplitComplex>
    private var windowed: [Float]
    private var evens: [Float]
    private var odds: [Float]
    private var outReal: [Float]
    private var outImag: [Float]

    public init(sampleRate: Double, bandCount: Int = 4, fftSize: Int = 1024,
                lowFrequency: Double = 60, highFrequency: Double = 12_000) {
        precondition(bandCount > 0 && fftSize >= 4 && fftSize & (fftSize - 1) == 0)
        self.fftSize = fftSize
        self.bandCount = bandCount
        let ratio = highFrequency / lowFrequency
        let edges = (0...bandCount).map { lowFrequency * pow(ratio, Double($0) / Double(bandCount)) }
        bandEdges = edges
        let w = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                            count: fftSize, isHalfWindow: false)
        window = w
        normalization = 1 / max(vDSP.sum(w), .leastNormalMagnitude)
        let binWidth = sampleRate / Double(fftSize)
        let maxBin = fftSize / 2 - 1
        bandBins = (0..<bandCount).map { i in
            let lo = Int((edges[i] / binWidth).rounded(.up))
            let hi = Int((edges[i + 1] / binWidth).rounded(.up))  // exclusive
            let first = min(max(lo, 1), maxBin)
            if hi > first { return first..<min(hi, maxBin + 1) }
            let nearest = min(max(Int(((edges[i] + edges[i + 1]) / 2 / binWidth).rounded()), 1), maxBin)
            return nearest..<(nearest + 1)
        }
        guard let fft = vDSP.FFT(log2n: vDSP_Length(fftSize.trailingZeroBitCount), radix: .radix2,
                                 ofType: DSPSplitComplex.self) else {
            preconditionFailure("unsupported FFT size \(fftSize)")
        }
        self.fft = fft
        windowed = [Float](repeating: 0, count: fftSize)
        evens = [Float](repeating: 0, count: fftSize / 2)
        odds = evens
        outReal = evens
        outImag = evens
    }

    /// samples.count must equal fftSize; returns bandCount values in 0...1.
    public func bands(_ samples: [Float]) -> [Double] {
        guard samples.count == fftSize else { return [Double](repeating: 0, count: bandCount) }
        for i in 0..<fftSize {
            let s = samples[i]
            windowed[i] = s.isFinite ? min(max(s, -1), 1) * window[i] : 0
        }
        for i in 0..<fftSize / 2 {
            evens[i] = windowed[2 * i]
            odds[i] = windowed[2 * i + 1]
        }
        evens.withUnsafeMutableBufferPointer { er in
            odds.withUnsafeMutableBufferPointer { ei in
                outReal.withUnsafeMutableBufferPointer { or in
                    outImag.withUnsafeMutableBufferPointer { oi in
                        let input = DSPSplitComplex(realp: er.baseAddress!, imagp: ei.baseAddress!)
                        var output = DSPSplitComplex(realp: or.baseAddress!, imagp: oi.baseAddress!)
                        fft.forward(input: input, output: &output)
                    }
                }
            }
        }
        // vDSP real FFT output is scaled 2x; normalization folds in the 2/sum(window) and the 1/2.
        return bandBins.map { range in
            var peak: Float = 0
            for k in range {
                peak = max(peak, hypot(outReal[k], outImag[k]) * normalization)
            }
            let db = 20 * log10(max(Double(peak), 1e-9))
            let level = (db + 60) / 60
            return level.isFinite ? min(max(level, 0), 1) : 0
        }
    }
}

/// Fast-attack, slow-decay smoothing of band levels.
public struct BandSmoother: Sendable {
    private let attack: Double
    private let decay: Double
    public private(set) var levels: [Double]

    public init(bandCount: Int, attack: Double = 0.6, decay: Double = 0.15) {
        self.attack = attack
        self.decay = decay
        levels = [Double](repeating: 0, count: bandCount)
    }

    public mutating func update(_ targets: [Double]) -> [Double] {
        for i in levels.indices {
            let target = i < targets.count ? targets[i] : 0
            let rate = target > levels[i] ? attack : decay
            levels[i] += (target - levels[i]) * rate
        }
        return levels
    }
}
