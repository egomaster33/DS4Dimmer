import Foundation

/// Turns audio into a 0...1 pulse that jumps on each beat and falls away between them.
struct MusicMeter {
    private(set) var pulse = 0.0
    /// Seconds since anything audible was playing.
    private(set) var silence = Double.infinity

    private var bass = 0.0
    private var high = 0.0
    private var low = 0.0

    /// Adds a short block of mono samples (about 10 ms works well).
    mutating func add(_ samples: [Float], sampleRate: Double) {
        guard !samples.isEmpty, sampleRate > 0 else { return }
        let time = Double(samples.count) / sampleRate

        // Beats are mostly in the bass, so follow sound below about 150 Hz, plus a little of everything.
        let smoothing = 1 - exp(-2 * .pi * 150 / sampleRate)
        var bassPower = 0.0, fullPower = 0.0
        for sample in samples {
            let s = sample.isFinite ? Double(sample) : 0
            bass += (s - bass) * smoothing
            bassPower += bass * bass
            fullPower += s * s
        }
        let full = (fullPower / Double(samples.count)).squareRoot()
        let loudness = (bassPower / Double(samples.count)).squareRoot() + 0.3 * full
        silence = full > 0.0005 ? 0 : silence + time

        // Track the recent loud and quiet points, so it works at any volume and with any song.
        func fade(_ halfLife: Double) -> Double { pow(0.5, time / halfLife) }
        high = max(loudness, low + (high - low) * fade(4))
        low = min(loudness, high - (high - low) * fade(4))
        let range = high - low
        let position = range > 0.0005 ? (loudness - low) / range : 0

        pulse = max(position * position, pulse * fade(0.12))
    }
}
