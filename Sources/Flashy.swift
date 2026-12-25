import Foundation

/// One step of the Flashy effect: fade from one colour to the next, then hold it.
struct Fade {
    static let interval: TimeInterval = 5
    static let duration: TimeInterval = 1.5

    let from: RGB
    let to: RGB

    func color(after elapsed: TimeInterval) -> RGB {
        let x = min(max(elapsed / Self.duration, 0), 1)
        let t = x * x * (3 - 2 * x) // ease in and out
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) + (Double(b) - Double(a)) * t).rounded()) }
        return RGB(r: mix(from.r, to.r), g: mix(from.g, to.g), b: mix(from.b, to.b))
    }
}

extension RGB {
    /// A fully saturated colour. `hue` is in turns: 0 is red, 1/3 green, 2/3 blue.
    init(hue: Double) {
        let h = (hue - hue.rounded(.down)) * 6
        func channel(_ offset: Double) -> UInt8 {
            let k = (offset + h).truncatingRemainder(dividingBy: 6)
            return UInt8((255 * (1 - max(0, min(1, min(k, 4 - k))))).rounded())
        }
        self.init(r: channel(5), g: channel(3), b: channel(1))
    }
}

/// Moves to a new random colour every few seconds, starting from the colour already showing.
final class Flashy {
    /// Called with every colour to show, about 20 times a second during a fade.
    var onColor: ((RGB) -> Void)?
    /// Called once per change with the colour being faded to.
    var onTarget: ((RGB) -> Void)?

    private(set) var current = RGB(r: 0, g: 0, b: 0)
    private(set) var running = false
    private var fade = Fade(from: RGB(r: 0, g: 0, b: 0), to: RGB(r: 0, g: 0, b: 0))
    private var hue = Double.random(in: 0..<1)
    private var started: TimeInterval = 0
    private var timer: Timer?

    func start(from color: RGB) {
        guard !running else { return }
        running = true
        current = color
        next()
    }

    func stop() {
        running = false
        timer?.invalidate()
        timer = nil
    }

    private func next() {
        // Move at least a fifth of the way round the colour wheel so every change is obvious.
        hue = (hue + .random(in: 0.2...0.8)).truncatingRemainder(dividingBy: 1)
        fade = Fade(from: current, to: RGB(hue: hue))
        started = ProcessInfo.processInfo.systemUptime
        onTarget?(fade.to)
        tick()
    }

    private func tick() {
        guard running else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        if elapsed >= Fade.interval { return next() }
        current = fade.color(after: elapsed)
        onColor?(current)
        // Nothing changes once the fade is done, so sleep until the next one.
        schedule(after: elapsed < Fade.duration ? 0.05 : Fade.interval - elapsed)
    }

    private func schedule(after delay: TimeInterval) {
        timer?.invalidate()
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}
