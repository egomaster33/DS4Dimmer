import Foundation
import IOKit.hid

/// Finds DualShock 4 controllers and writes the light bar colour to them.
final class ControllerManager {
    /// Called on the main thread with (connected controllers, controllers whose last write failed).
    var onStatus: ((Int, Int) -> Void)?

    /// nil means "leave the light bar alone".
    var color: RGB? { didSet { if color != oldValue { apply() } } }

    private static let sony = 0x054C
    // DS4 v1, DS4 v2, Sony's USB wireless adaptor
    private static let products = [0x05C4, 0x09CC, 0x0BA0]

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var devices: Set<IOHIDDevice> = []
    private var timer: Timer?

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
            let me = Unmanaged<ControllerManager>.fromOpaque(context!).takeUnretainedValue()
            me.devices.insert(device)
            me.apply()
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            let me = Unmanaged<ControllerManager>.fromOpaque(context!).takeUnretainedValue()
            me.devices.remove(device)
            me.apply()
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))

        // macOS and games also set the colour, so keep putting ours back.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.apply() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func apply() {
        var failures = 0
        if let color {
            for device in devices where !write(color, to: device) { failures += 1 }
        }
        onStatus?(devices.count, failures)
    }

    private func write(_ color: RGB, to device: IOHIDDevice) -> Bool {
        let transport = IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String ?? ""
        let report = transport.hasPrefix("Bluetooth") ? LightReport.bluetooth(color) : LightReport.usb(color)
        return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(report[0]),
                                    report, report.count) == kIOReturnSuccess
    }
}
