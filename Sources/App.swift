import ServiceManagement
import SwiftUI

struct Swatch: Identifiable {
    let id: String
    let rgb: RGB
    var color: Color {
        Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255)
    }

    static let customID = "Custom"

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
    @Published var custom: RGB { didSet { save() } }
    @Published var iconStyle: MenuBarIconStyle { didSet { save() } }
    @Published var flashy: Bool { didSet { save() } }
    /// The colour Flashy is currently fading to, for the menu bar icon.
    @Published private var flashyTarget: RGB?
    @Published private(set) var status = "No PS4 controller connected"
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let controllers = ControllerManager()
    private let wheel = ColorWheel()
    private let effect = Flashy()
    private let defaults = UserDefaults.standard

    init() {
        defaults.register(defaults: ["enabled": true, "brightness": 0.2, "color": "Blue",
                                     "customColor": 0xFF0080, "menuBarIcon": MenuBarIconStyle.lightBar.rawValue])
        enabled = defaults.bool(forKey: "enabled")
        // The stored value could be corrupt; NaN or a huge number would crash the percentage label.
        let stored = defaults.double(forKey: "brightness")
        brightness = stored.isFinite ? min(max(stored, 0), 1) : 0.2
        swatchID = defaults.string(forKey: "color") ?? "Blue"
        custom = RGB(hex: defaults.integer(forKey: "customColor"))
        iconStyle = MenuBarIconStyle(rawValue: defaults.string(forKey: "menuBarIcon") ?? "") ?? .lightBar
        flashy = defaults.bool(forKey: "flashy")
        wheel.onPick = { [weak self] rgb in
            guard let self, self.swatchID == Swatch.customID else { return }
            self.custom = rgb
            if self.flashy { self.flashy = false }
        }
        effect.onColor = { [weak self] rgb in
            guard let self else { return }
            self.controllers.color = rgb.dimmed(to: self.brightness)
        }
        effect.onTarget = { [weak self] rgb in self?.flashyTarget = rgb }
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

    var selected: RGB {
        swatchID == Swatch.customID ? custom : (Swatch.all.first { $0.id == swatchID } ?? Swatch.all[0]).rgb
    }

    var menuBarIcon: NSImage {
        let color = flashy ? flashyTarget ?? selected : selected
        let lit = enabled && brightness > 0 && color != RGB(r: 0, g: 0, b: 0)
        return MenuBarIcon.image(style: iconStyle, color: lit ? color : nil)
    }

    /// Choosing a colour also ends Flashy.
    func choose(_ id: String) {
        swatchID = id
        if flashy { flashy = false }
    }

    func chooseCustom() {
        choose(Swatch.customID)
        wheel.show(custom)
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
        defaults.set(custom.hex, forKey: "customColor")
        defaults.set(iconStyle.rawValue, forKey: "menuBarIcon")
        defaults.set(flashy, forKey: "flashy")
        push()
    }

    private func push() {
        if enabled, flashy, brightness > 0 {
            effect.start(from: selected)
            controllers.color = effect.current.dimmed(to: brightness)
        } else {
            effect.stop()
            controllers.color = enabled ? selected.dimmed(to: brightness) : nil
        }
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
            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: $model.enabled) { Text("Control light bar").font(.headline) }
                    .toggleStyle(.switch)
                Text(model.status).font(.caption).foregroundStyle(.secondary)
            }

            Group {
                HStack {
                    Image(systemName: "sun.min")
                    Slider(value: $model.brightness, in: 0...1).accessibilityLabel("Brightness")
                    Text(model.brightness == 0 ? "Off" : "\(Int((model.brightness * 100).rounded(.up)))%")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                HStack(spacing: 6) {
                    ForEach(Swatch.all) { swatch in
                        swatchButton(swatch.id, fill: swatch.color) { model.choose(swatch.id) }
                    }
                    swatchButton(Swatch.customID, help: "Choose any color", fill: Self.rainbow) {
                        model.chooseCustom()
                    }
                }
                Toggle("Flashy", isOn: $model.flashy)
                    .help("Fade to a new random color every 5 seconds")
            }
            .disabled(!model.enabled)
            .opacity(model.enabled ? 1 : 0.4)

            Divider()
            Picker("Menu bar icon", selection: $model.iconStyle) {
                ForEach(MenuBarIconStyle.allCases) { Text($0.rawValue).tag($0) }
            }
            Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin },
                                                    set: { model.setLaunchAtLogin($0) }))
            HStack {
                Spacer()
                Button("About") { About.show() }
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 280)
    }

    private static let rainbow = AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red],
                                                 center: .center)

    private func swatchButton(_ id: String, help: String? = nil, fill: some ShapeStyle,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(fill)
                .overlay(Circle().strokeBorder(.secondary.opacity(0.5)))
                .padding(3)
                .overlay(Circle().strokeBorder(.primary, lineWidth: model.swatchID == id && !model.flashy ? 2 : 0))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(.plain)
        .help(help ?? id)
        .accessibilityLabel(help ?? id)
    }
}

@main
struct DS4DimmerApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        MenuBarExtra { Panel(model: model) } label: { Image(nsImage: model.menuBarIcon) }
            .menuBarExtraStyle(.window)
    }
}
