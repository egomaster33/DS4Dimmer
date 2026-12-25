import ServiceManagement
import SwiftUI

struct Swatch: Identifiable {
    let id: String
    let rgb: RGB
    var color: Color {
        Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255)
    }

    static let all = [
        Swatch(id: "Blue", rgb: RGB(r: 0, g: 0, b: 255)),
        Swatch(id: "Cyan", rgb: RGB(r: 0, g: 200, b: 255)),
        Swatch(id: "Green", rgb: RGB(r: 0, g: 255, b: 0)),
        Swatch(id: "Orange", rgb: RGB(r: 255, g: 90, b: 0)),
        Swatch(id: "Red", rgb: RGB(r: 255, g: 0, b: 0)),
        Swatch(id: "Purple", rgb: RGB(r: 140, g: 0, b: 255)),
        Swatch(id: "White", rgb: RGB(r: 255, g: 255, b: 255)),
    ]
}

final class Model: ObservableObject {
    @Published var enabled: Bool { didSet { save() } }
    @Published var brightness: Double { didSet { save() } }
    @Published var swatchID: String { didSet { save() } }
    @Published private(set) var status = "No PS4 controller connected"
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let controllers = ControllerManager()
    private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: ["enabled": true, "brightness": 0.2, "color": "Blue"])
        enabled = defaults.bool(forKey: "enabled")
        // The stored value could be corrupt; NaN or a huge number would crash the percentage label.
        let stored = defaults.double(forKey: "brightness")
        brightness = stored.isFinite ? min(max(stored, 0), 1) : 0.2
        swatchID = defaults.string(forKey: "color") ?? "Blue"
        controllers.onStatus = { [weak self] connected, failed in
            let text = switch (connected, failed) {
            case (0, _): "No PS4 controller connected"
            case (_, 1...): "Couldn't write to the controller"
            case (1, _): "1 controller connected"
            default: "\(connected) controllers connected"
            }
            if self?.status != text { self?.status = text }
        }
        push()
        controllers.start()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Launch at login: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func save() {
        defaults.set(enabled, forKey: "enabled")
        defaults.set(brightness, forKey: "brightness")
        defaults.set(swatchID, forKey: "color")
        push()
    }

    private func push() {
        let swatch = Swatch.all.first { $0.id == swatchID } ?? Swatch.all[0]
        controllers.color = enabled ? swatch.rgb.dimmed(to: brightness) : nil
    }
}

enum About {
    static let repository = URL(string: "https://github.com/egomaster33/DS4Dimmer")!

    static func show() {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let credits = NSAttributedString(string: "Source code and help on GitHub", attributes: [
            .link: repository,
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .paragraphStyle: centered,
        ])
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}

struct Panel: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $model.enabled) { Text("Control light bar").font(.headline) }
                .toggleStyle(.switch)

            Group {
                HStack {
                    Image(systemName: "sun.min")
                    Slider(value: $model.brightness, in: 0...1).accessibilityLabel("Brightness")
                    Text(model.brightness == 0 ? "Off" : "\(Int((model.brightness * 100).rounded(.up)))%")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                HStack(spacing: 10) {
                    ForEach(Swatch.all) { swatch in
                        Button { model.swatchID = swatch.id } label: {
                            Circle().fill(swatch.color)
                                .overlay(Circle().strokeBorder(.secondary.opacity(0.5)))
                                .padding(3)
                                .overlay(Circle().strokeBorder(.primary,
                                                               lineWidth: model.swatchID == swatch.id ? 2 : 0))
                                .frame(width: 26, height: 26)
                        }
                        .buttonStyle(.plain)
                        .help(swatch.id)
                        .accessibilityLabel(swatch.id)
                    }
                }
            }
            .disabled(!model.enabled)
            .opacity(model.enabled ? 1 : 0.4)

            Divider()
            Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin },
                                                    set: { model.setLaunchAtLogin($0) }))
            HStack {
                Text(model.status).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("About") { About.show() }
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 280)
    }
}

@main
struct DS4DimmerApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        MenuBarExtra("DS4 Dimmer", systemImage: "gamecontroller.fill") { Panel(model: model) }
            .menuBarExtraStyle(.window)
    }
}
