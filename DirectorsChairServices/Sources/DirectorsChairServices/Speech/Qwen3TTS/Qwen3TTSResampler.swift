//
//  Qwen3TTSResampler.swift
//  DirectorsChairServices
//
//  Plain Swift, no MLX: it sits outside the `arch(arm64)` guard the voice
//  model's own files carry, because take export and the sound tools use it
//  on every architecture the app is built for (the release build is
//  universal, and its Intel half could not find it inside the guard).
//

import Foundation

// MARK: - Resampling

/// Band-limited (Hann-windowed sinc) sample-rate conversion for mono audio.
enum Qwen3TTSResampler {
    static func resample(_ samples: [Float], from sourceRate: Int, to targetRate: Int) -> [Float] {
        guard sourceRate != targetRate, sourceRate > 0, targetRate > 0, !samples.isEmpty else { return samples }

        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let divisor = gcd(sourceRate, targetRate)
        let up = targetRate / divisor
        let down = sourceRate / divisor

        // Cut-off at the lower of the two Nyquist rates, 16 zero crossings either side.
        let cutoff = min(1.0, Double(targetRate) / Double(sourceRate))
        let halfWidth = 16.0 / cutoff
        let reach = Int(halfWidth.rounded(.up))
        let tapCount = 2 * reach

        // One filter per fractional position (output sample m sits at input position m·down / up).
        var filters = [Float](repeating: 0, count: up * tapCount)
        for phase in 0 ..< up {
            let fraction = Double(phase) / Double(up)
            var taps = [Double](repeating: 0, count: tapCount)
            for tap in 0 ..< tapCount {
                let distance = Double(tap - reach + 1) - fraction
                guard abs(distance) < halfWidth else { continue }
                let x = Double.pi * cutoff * distance
                let sinc = abs(x) < 1e-12 ? 1.0 : sin(x) / x
                taps[tap] = cutoff * sinc * 0.5 * (1 + cos(Double.pi * distance / halfWidth))
            }
            let gain = taps.reduce(0, +)
            for tap in 0 ..< tapCount {
                filters[phase * tapCount + tap] = Float(taps[tap] / gain)
            }
        }

        let outputCount = Int((Double(samples.count) * Double(up) / Double(down)).rounded())
        var output = [Float](repeating: 0, count: outputCount)
        samples.withUnsafeBufferPointer { input in
            filters.withUnsafeBufferPointer { filters in
                for index in 0 ..< outputCount {
                    let position = index * down
                    let first = position / up - reach + 1
                    let filter = (position % up) * tapCount
                    var sum: Float = 0
                    for tap in max(0, -first) ..< min(tapCount, input.count - first) {
                        sum += input[first + tap] * filters[filter + tap]
                    }
                    output[index] = sum
                }
            }
        }
        return output
    }
}
