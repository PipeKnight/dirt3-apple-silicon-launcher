import AppKit
import GameController
import IOKit.hid

enum TriggerStyle: String, CaseIterable, Codable {
    case classic, forza, off

    var title: String {
        switch self {
        case .classic: "DiRT 3"
        case .forza: "Forza-style"
        case .off: "Off"
        }
    }
}

enum HandleFeedback: String, CaseIterable, Codable {
    case native, audio

    var title: String {
        switch self {
        case .native: "Game vibration"
        case .audio: "Game vibration + audio"
        }
    }
}

enum DualSenseOption: String, CaseIterable, Codable {
    case shiftOnBrake = "SHIFT_ON_BRAKE"
    case endWall = "END_WALL"
    case brakeWall = "BRAKE_WALL"
    case handbrake = "HANDBRAKE"
    case throttleCurve = "THROTTLE_CURVE"
    case redline = "REDLINE"
    case idle = "IDLE"
    case wheelspin = "WHEELSPIN"
    case shiftLights = "SHIFT_LIGHTS"
    case brakeLight = "BRAKE_LIGHT"

    var title: String {
        switch self {
        case .shiftOnBrake: "Play the Forza-style shift on L2 too"
        case .endWall: "Firm stop near the end of travel"
        case .brakeWall: "Firm stop halfway through L2"
        case .handbrake: "Stiffer L2 while using the handbrake"
        case .throttleCurve: "Progressive resistance on R2"
        case .redline: "R2 buzz near the shift point"
        case .idle: "R2 pulse at idle"
        case .wheelspin: "R2 buzz when wheels spin"
        case .shiftLights: "RPM on the light bar and player LEDs"
        case .brakeLight: "Mic LED pulses during brake lockup"
        }
    }
}

struct DualSenseSettings: Codable {
    var brake = TriggerStyle.classic
    var pulse = TriggerStyle.classic
    var shift = TriggerStyle.classic
    var handles = HandleFeedback.native
    var options: Set<DualSenseOption> = []
    var brakeForce = 80
    var pulseForce = 20
    var shiftForce = 255
    var audioGain = 100
    var lightBrightness = 30
    var pulseFrequency = 10
    var shiftFrequency = 10
    var shiftLength = 100
    var shiftPoint = 93

    private static let key = "dualSenseFeedbackSettings"
    static let deviceKey = "dualSenseTriggerDevice"
    static let telemetryKey = "dualSenseTelemetryTarget"
    static var original: Self { Self() }
    static var forza: Self {
        var settings = Self()
        settings.brake = .forza
        settings.pulse = .forza
        settings.shift = .forza
        settings.options = [.shiftOnBrake, .endWall, .handbrake, .throttleCurve,
                            .redline, .idle, .wheelspin, .shiftLights, .brakeLight]
        return settings
    }

    private func checked() -> Self {
        var bounded = self
        bounded.brakeForce = min(255, max(0, brakeForce))
        bounded.pulseForce = min(255, max(0, pulseForce))
        bounded.shiftForce = min(255, max(0, shiftForce))
        bounded.audioGain = min(500, max(0, audioGain))
        bounded.lightBrightness = min(100, max(0, lightBrightness))
        bounded.pulseFrequency = min(60, max(1, pulseFrequency))
        bounded.shiftFrequency = min(60, max(1, shiftFrequency))
        bounded.shiftLength = min(500, max(30, shiftLength))
        bounded.shiftPoint = min(100, max(75, shiftPoint))
        return bounded
    }

    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(Self.self, from: data) else { return original }
        return settings.checked()
    }

    func save() {
        if let data = try? JSONEncoder().encode(checked()) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func encodeProfile() -> String? {
        guard let data = try? JSONEncoder().encode(checked()) else { return nil }
        return "DIRT3-DS1:" + data.base64EncodedString()
    }

    static func decodeProfile(_ text: String) -> Self? {
        let code = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "DIRT3-DS1:"
        guard code.utf8.count <= 4_096, code.hasPrefix(prefix),
              let data = Data(base64Encoded: String(code.dropFirst(prefix.count))),
              let settings = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        return settings.checked()
    }

    var environment: [String: String] {
        var result = [
            "MAC32_DIRT3_BRAKE_STYLE": brake.rawValue,
            "MAC32_DIRT3_PULSE_STYLE": pulse.rawValue,
            "MAC32_DIRT3_SHIFT_STYLE": shift.rawValue,
            "MAC32_DIRT3_HANDLE_FEEDBACK": handles.rawValue,
            "MAC32_DIRT3_BRAKE_FORCE": String(brakeForce),
            "MAC32_DIRT3_PULSE_FORCE": String(pulseForce),
            "MAC32_DIRT3_SHIFT_FORCE": String(shiftForce),
            "MAC32_DIRT3_AUDIO_HAPTICS_GAIN": String(audioGain),
            "MAC32_DIRT3_LIGHT_BRIGHTNESS": String(lightBrightness),
            "MAC32_DIRT3_PULSE_FREQUENCY": String(pulseFrequency),
            "MAC32_DIRT3_SHIFT_FREQUENCY": String(shiftFrequency),
            "MAC32_DIRT3_SHIFT_LENGTH": String(shiftLength),
            "MAC32_DIRT3_SHIFT_POINT": String(shiftPoint),
        ]
        for option in DualSenseOption.allCases {
            result["MAC32_DIRT3_DS_" + option.rawValue] = options.contains(option) ? "1" : "0"
        }
        result["MAC32_DIRT3_DS_DEVICE"] = UserDefaults.standard.string(forKey: Self.deviceKey) ?? ""
        result["MAC32_DIRT3_TELEMETRY_TARGET"] = UserDefaults.standard.string(forKey: Self.telemetryKey) ?? ""
        return result
    }
}

@MainActor
final class DualSensePanel: NSObject {
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 540, height: 630),
                                styleMask: [.titled], backing: .buffered, defer: false)
    private let brake = NSPopUpButton()
    private let pulse = NSPopUpButton()
    private let shift = NSPopUpButton()
    private let handles = NSPopUpButton()
    private let status = NSTextField(labelWithString: "")
    private let battery = NSTextField(labelWithString: "")
    private let device = NSPopUpButton()
    private let telemetry = NSTextField()
    private let test = NSButton(title: "Test Triggers", target: nil, action: nil)
    private let previewEffect = NSPopUpButton()
    private var switches: [DualSenseOption: NSButton] = [:]
    private var sliders: [NSSlider] = []
    private var readouts: [NSTextField] = []
    private var settings = DualSenseSettings.load()

    override init() {
        super.init()
        panel.title = "DualSense Feedback"
        panel.isReleasedWhenClosed = false

        for menu in [brake, pulse, shift] {
            menu.addItems(withTitles: TriggerStyle.allCases.map(\.title))
        }
        handles.addItems(withTitles: HandleFeedback.allCases.map(\.title))
        for menu in [brake, pulse, shift, handles] {
            menu.target = self
            menu.action = #selector(updateControls)
        }

        let intro = NSTextField(wrappingLabelWithString: "Choose an effect for each control. Changes apply the next time you click Play.")
        intro.textColor = .secondaryLabelColor
        let rows: [[NSView]] = [
            [NSTextField(labelWithString: "Brake resistance"), brake],
            [NSTextField(labelWithString: "Brake lockup"), pulse],
            [NSTextField(labelWithString: "Gear changes"), shift],
            [NSTextField(labelWithString: "Handle vibration"), handles],
        ]
        let comparisons = NSGridView(views: rows)
        comparisons.column(at: 0).xPlacement = .trailing
        comparisons.column(at: 1).xPlacement = .leading
        comparisons.columnSpacing = 12

        let effects = DualSenseOption.allCases.map { option in
            let button = NSButton(checkboxWithTitle: option.title, target: self, action: #selector(updateControls))
            switches[option] = button
            return button
        }
        let parameters: [(String, ClosedRange<Double>)] = [
            ("Brake force", 0...255), ("Lockup strength", 0...255), ("Shift strength", 0...255),
            ("Audio gain", 0...500), ("Light brightness", 0...100), ("Lockup frequency", 1...60),
            ("Shift frequency", 1...60), ("Shift duration", 30...500), ("Shift point", 75...100),
        ]
        let tuning = NSGridView(views: parameters.map { title, limits in
            let slider = NSSlider(value: limits.lowerBound, minValue: limits.lowerBound, maxValue: limits.upperBound,
                                  target: self, action: #selector(updateControls))
            slider.setAccessibilityLabel(title)
            slider.widthAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
            let value = NSTextField(labelWithString: "")
            value.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
            sliders.append(slider)
            readouts.append(value)
            return [NSTextField(labelWithString: title), slider, value]
        })
        tuning.column(at: 0).xPlacement = .trailing
        tuning.column(at: 1).xPlacement = .fill
        tuning.column(at: 2).xPlacement = .leading
        tuning.column(at: 2).width = 46
        tuning.columnSpacing = 8

        let split = NSStackView(views: [stack(effects), tuning])
        split.alignment = .top
        split.spacing = 12
        let presets = NSStackView(views: [
            button("DiRT 3 Defaults", #selector(resetOriginal)),
            button("Forza-style Preset", #selector(resetForza)),
            button("Copy Profile", #selector(copyProfile)),
            button("Paste Profile", #selector(pasteProfile)),
        ])
        presets.spacing = 8
        let hardware = NSStackView(views: [
            NSTextField(labelWithString: "Trigger output"), device,
            button("Refresh", #selector(refreshDevices)), battery,
        ])
        device.target = self
        device.action = #selector(selectDevice)
        test.target = self
        test.action = #selector(preview)
        test.bezelStyle = .rounded
        previewEffect.addItems(withTitles: ["Connection", "Brake resistance", "Brake lockup", "Gear changes"])
        let previews = NSStackView(views: [previewEffect, test])
        telemetry.placeholderString = "127.0.0.1:20777 or [::1]:20777"
        telemetry.toolTip = "Optional. Sends the game's 152-byte DiRT 3 motion packets to this address."
        telemetry.delegate = self
        let forwarding = NSStackView(views: [NSTextField(labelWithString: "Forward telemetry to"), telemetry])
        telemetry.widthAnchor.constraint(greaterThanOrEqualToConstant: 230).isActive = true
        status.textColor = .secondaryLabelColor
        let done = button("Done", #selector(close))
        done.keyEquivalent = "\r"
        let content = stack([intro, comparisons, split, presets, hardware, previews, forwarding, status, done])
        content.spacing = 14
        let container = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        panel.contentView = container
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 22),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -22),
            content.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            intro.widthAnchor.constraint(equalTo: content.widthAnchor),
        ])
        panel.setContentSize(NSSize(width: 660, height: 650))
    }

    func show(attachedTo window: NSWindow) {
        settings = .load()
        status.stringValue = ""
        populate()
        refreshDevices()
        telemetry.stringValue = UserDefaults.standard.string(forKey: DualSenseSettings.telemetryKey) ?? ""
        window.beginSheet(panel)
    }

    private func button(_ title: String, _ action: Selector) -> NSButton {
        let control = NSButton(title: title, target: self, action: action)
        control.bezelStyle = .rounded
        return control
    }

    private func stack(_ controls: [NSView]) -> NSStackView {
        let view = NSStackView(views: controls)
        view.orientation = .vertical
        view.alignment = .leading
        view.spacing = 6
        return view
    }

    private func populate() {
        brake.selectItem(at: TriggerStyle.allCases.firstIndex(of: settings.brake) ?? 0)
        pulse.selectItem(at: TriggerStyle.allCases.firstIndex(of: settings.pulse) ?? 0)
        shift.selectItem(at: TriggerStyle.allCases.firstIndex(of: settings.shift) ?? 0)
        handles.selectItem(at: HandleFeedback.allCases.firstIndex(of: settings.handles) ?? 0)
        for (option, control) in switches { control.state = settings.options.contains(option) ? .on : .off }
        let values = [settings.brakeForce, settings.pulseForce, settings.shiftForce, settings.audioGain,
                      settings.lightBrightness, settings.pulseFrequency, settings.shiftFrequency,
                      settings.shiftLength, settings.shiftPoint]
        for (slider, value) in zip(sliders, values) { slider.integerValue = value }
        updateControls()
    }

    @objc private func updateControls() {
        settings.brake = TriggerStyle.allCases[brake.indexOfSelectedItem]
        settings.pulse = TriggerStyle.allCases[pulse.indexOfSelectedItem]
        settings.shift = TriggerStyle.allCases[shift.indexOfSelectedItem]
        settings.handles = HandleFeedback.allCases[handles.indexOfSelectedItem]
        settings.options = Set(switches.compactMap { option, control in control.state == .on ? option : nil })
        settings.brakeForce = sliders[0].integerValue
        settings.pulseForce = sliders[1].integerValue
        settings.shiftForce = sliders[2].integerValue
        settings.audioGain = sliders[3].integerValue
        settings.lightBrightness = sliders[4].integerValue
        settings.pulseFrequency = sliders[5].integerValue
        settings.shiftFrequency = sliders[6].integerValue
        settings.shiftLength = sliders[7].integerValue
        settings.shiftPoint = sliders[8].integerValue
        let units = ["", "", "", "%", "%", " Hz", " Hz", " ms", "%"]
        for (index, label) in readouts.enumerated() {
            label.stringValue = "\(sliders[index].integerValue)\(units[index])"
        }
        switches[.shiftOnBrake]?.isEnabled = settings.shift == .forza
        switches[.endWall]?.isEnabled = settings.shift == .forza
        sliders[0].isEnabled = settings.brake == .forza
        sliders[1].isEnabled = settings.pulse == .forza
        sliders[2].isEnabled = settings.shift == .forza
        sliders[3].isEnabled = settings.handles == .audio
        sliders[4].isEnabled = settings.options.contains(.shiftLights)
        sliders[5].isEnabled = settings.pulse == .forza
        sliders[6].isEnabled = settings.shift == .forza
        sliders[7].isEnabled = settings.shift == .forza
        sliders[8].isEnabled = settings.options.contains(.redline) || settings.options.contains(.shiftLights)
        settings.save()
    }

    @objc private func resetOriginal() { settings = .original; populate() }
    @objc private func resetForza() { settings = .forza; populate() }

    @objc private func copyProfile() {
        guard let text = settings.encodeProfile() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        status.stringValue = "Feedback profile copied."
    }

    @objc private func pasteProfile() {
        guard let text = NSPasteboard.general.string(forType: .string),
              let profile = DualSenseSettings.decodeProfile(text) else {
            status.stringValue = "No DiRT 3 feedback profile on the clipboard."
            return
        }
        settings = profile
        populate()
        status.stringValue = "Feedback profile applied."
    }

    @objc private func refreshDevices() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching = [0x0ce6, 0x0df2].map { productID in
            [kIOHIDVendorIDKey: 0x054c, kIOHIDProductIDKey: productID,
             kIOHIDPrimaryUsagePageKey: 1, kIOHIDPrimaryUsageKey: 5]
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        let entries = devices.compactMap { pad -> (id: String, title: String)? in
            guard let serial = IOHIDDeviceGetProperty(pad, kIOHIDSerialNumberKey as CFString) as? String,
                  !serial.isEmpty,
                  let transport = IOHIDDeviceGetProperty(pad, kIOHIDTransportKey as CFString) as? String else { return nil }
            let name = IOHIDDeviceGetProperty(pad, kIOHIDProductKey as CFString) as? String ?? "DualSense"
            return ("\(transport)/\(serial)", "\(name), \(transport) · \(serial.suffix(4))")
        }.sorted { $0.title < $1.title }
        let saved = UserDefaults.standard.string(forKey: DualSenseSettings.deviceKey) ?? ""
        device.removeAllItems()
        device.addItem(withTitle: "Auto")
        device.lastItem?.representedObject = ""
        for entry in entries {
            let item = NSMenuItem(title: entry.title, action: nil, keyEquivalent: "")
            item.representedObject = entry.id
            device.menu?.addItem(item)
        }
        if !saved.isEmpty && !entries.contains(where: { $0.id == saved }) {
            device.addItem(withTitle: "Saved controller unavailable")
            device.lastItem?.representedObject = saved
        }
        if let item = device.itemArray.first(where: { $0.representedObject as? String == saved }) {
            device.select(item)
        }
        let pads = GCController.controllers().filter { $0.extendedGamepad is GCDualSenseGamepad }
        if pads.count == 1, let info = pads.first?.battery, info.batteryLevel >= 0 {
            let charging = info.batteryState == .charging ? " (charging)" : ""
            battery.stringValue = "\(Int((info.batteryLevel * 100).rounded()))%\(charging)"
        } else {
            battery.stringValue = ""
        }
    }

    @objc private func selectDevice() {
        let value = device.selectedItem?.representedObject as? String ?? ""
        UserDefaults.standard.set(value, forKey: DualSenseSettings.deviceKey)
    }

    @objc private func preview() {
        guard test.isEnabled else { return }
        let runtime = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Mac32.app/Contents/MacOS/mac32")
        let process = Process()
        process.executableURL = runtime
        let scenarios = ["connection", "brake", "lockup", "shift"]
        process.arguments = ["--dirt3-dualsense-preview", scenarios[previewEffect.indexOfSelectedItem]]
        process.environment = ProcessInfo.processInfo.environment.merging(settings.environment) { _, selected in selected }
        test.isEnabled = false
        status.stringValue = "Try pressing L2 and R2 now."
        process.terminationHandler = { [weak self] process in
            let result = process.terminationStatus
            Task { @MainActor [weak self] in
                self?.test.isEnabled = true
                self?.status.stringValue = switch result {
                case 0: "Trigger test finished."
                case 2: "Connect one DualSense or choose a controller."
                default: "The controller did not accept the test."
                }
            }
        }
        do {
            try process.run()
        } catch {
            test.isEnabled = true
            status.stringValue = "The trigger test could not start."
        }
    }

    @objc private func close() {
        guard test.isEnabled else { return }
        panel.makeFirstResponder(nil)
        panel.sheetParent?.endSheet(panel)
    }
}

extension DualSensePanel: NSTextFieldDelegate {
    func controlTextDidEndEditing(_ notification: Notification) {
        let target = telemetry.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(target, forKey: DualSenseSettings.telemetryKey)
    }
}
