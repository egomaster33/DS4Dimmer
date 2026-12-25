import Foundation
import IOKit.hid

/// Finds DualShock 4 controllers, writes the light bar colour to them and watches their batteries.
final class ControllerManager {
    struct Status: Equatable {
        var connected = 0
        var failed = 0
        /// The lowest battery of all connected controllers.
        var battery: Battery?
        /// True while a controller is blinking red.
        var warning = false
        /// Whether that blink is in its red half, so the menu bar icon can keep time with it.
        var blinkOn = true
    }

    /// Called on the main thread after every write.
    var onStatus: ((Status) -> Void)?

    /// nil means "leave the light bar alone".
    var color: RGB? { didSet { if color != oldValue { apply() } } }

    /// Whether controllers with a low battery blink red, in place of `color`.
    var warnsWhenLow = true { didSet { if warnsWhenLow != oldValue { apply() } } }

    /// The battery percentage below which a controller blinks.
    var warningThreshold = 20 { didSet { if warningThreshold != oldValue { apply() } } }

    /// Full brightness on purpose: the warning has to be seen even when the light is dimmed or off.
    static let warningColor = RGB(r: 255, g: 0, b: 0)

    private static let sony = 0x054C
    private static let adaptor = 0x0BA0
    // DS4 v1, DS4 v2, Sony's USB wireless adaptor
    private static let products = [0x05C4, 0x09CC, adaptor]

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var controllers: [IOHIDDevice: BatteryReader] = [:]
    private var refreshTimer: Timer?
    private var batteryTimer: Timer?
    private var blinkTimer: Timer?
    private var blinkOn = true

    func start() {
        let matches = Self.products.map { [
            kIOHIDVendorIDKey: Self.sony,
            kIOHIDProductIDKey: $0,
            // The gamepad interface only
            kIOHIDPrimaryUsagePageKey: kHIDPage_GenericDesktop,
            kIOHIDPrimaryUsageKey: kHIDUsage_GD_GamePad,
        ] }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)

        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            Unmanaged<ControllerManager>.fromOpaque(context!).takeUnretainedValue().add(device)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            Unmanaged<ControllerManager>.fromOpaque(context!).takeUnretainedValue().remove(device)
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))

        // macOS and games also set the colour, so keep putting ours back.
        refreshTimer = repeating(every: 2) { [weak self] in self?.apply() }
        batteryTimer = repeating(every: 30) { [weak self] in self?.controllers.values.forEach { $0.read() } }
    }

    private func add(_ device: IOHIDDevice) {
        guard controllers[device] == nil else { return }
        let product = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int
        let reader = BatteryReader(device: device, adaptor: product == Self.adaptor)
        reader.onChange = { [weak self] in self?.apply() }
        controllers[device] = reader
        reader.read()
        apply()
    }

    private func remove(_ device: IOHIDDevice) {
        controllers.removeValue(forKey: device)?.stop()
        apply()
    }

    private func isWarning(_ reader: BatteryReader) -> Bool {
        color != nil && warnsWhenLow && reader.battery?.isLow(below: warningThreshold) == true
    }

    private func apply() {
        var status = Status(connected: controllers.count)
        for (device, reader) in controllers {
            var output = color
            if isWarning(reader) {
                status.warning = true
                output = blinkOn ? Self.warningColor : RGB(r: 0, g: 0, b: 0)
            }
            if let output, !write(output, to: device) { status.failed += 1 }
        }
        status.battery = controllers.values.compactMap(\.battery).min { $0.percent < $1.percent }
        setBlinking(status.warning)
        status.blinkOn = blinkOn
        onStatus?(status)
    }

    private func setBlinking(_ blinking: Bool) {
        if blinking, blinkTimer == nil {
            blinkTimer = repeating(every: 0.5) { [weak self] in
                self?.blinkOn.toggle()
                self?.apply()
            }
        } else if !blinking, blinkTimer != nil {
            blinkTimer?.invalidate()
            blinkTimer = nil
            blinkOn = true
        }
    }

    private func repeating(every interval: TimeInterval, _ action: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in action() }
        timer.tolerance = interval / 10
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private func write(_ color: RGB, to device: IOHIDDevice) -> Bool {
        let transport = IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String ?? ""
        let report = transport.hasPrefix("Bluetooth") ? LightReport.bluetooth(color) : LightReport.usb(color)
        return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(report[0]),
                                    report, report.count) == kIOReturnSuccess
    }
}

/// Reads one controller's battery level. The level arrives in the same report as the buttons, so this
/// listens only until one report has a battery level, keeps that, and stops listening again.
private final class BatteryReader {
    var onChange: (() -> Void)?
    private(set) var battery: Battery?

    private let device: IOHIDDevice
    private let adaptor: Bool
    private let buffer: UnsafeMutableBufferPointer<UInt8>
    private var listening = false

    init(device: IOHIDDevice, adaptor: Bool) {
        self.device = device
        self.adaptor = adaptor
        let size = IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString) as? Int ?? 0
        buffer = .allocate(capacity: max(size, 1024))
        buffer.initialize(repeating: 0)
    }

    deinit { buffer.deallocate() }

    func read() {
        guard !listening else { return }
        listening = true
        // The callback's reference keeps this object and its buffer alive until stop() releases it.
        IOHIDDeviceRegisterInputReportCallback(device, buffer.baseAddress!, buffer.count, { context, result, _, _, _, bytes, count in
            guard result == kIOReturnSuccess else { return }
            Unmanaged<BatteryReader>.fromOpaque(context!).takeUnretainedValue()
                .received(UnsafeBufferPointer(start: bytes, count: count))
        }, Unmanaged.passRetained(self).toOpaque())
    }

    func stop() {
        guard listening else { return }
        listening = false
        IOHIDDeviceRegisterInputReportCallback(device, buffer.baseAddress!, buffer.count, nil, nil)
        // Release later, in case a callback is still running.
        DispatchQueue.main.async { Unmanaged.passUnretained(self).release() }
    }

    private func received(_ report: UnsafeBufferPointer<UInt8>) {
        guard listening, let new = Battery(report: report, adaptor: adaptor) else { return }
        stop()
        // Don't keep button data around.
        buffer.update(repeating: 0)
        if new != battery {
            battery = new
            onChange?()
        }
    }
}
