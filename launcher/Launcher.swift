import AppKit
import UniformTypeIdentifiers

private let gameIdentifier = "com.feralinteractive.dirt3"
private let runtimeIdentifier = "com.khesin.mac32"
private let gameFileName = "DiRT 3 Complete Edition.app"
private let steamIdentifier = "com.valvesoftware.steam"
private let steamGameDirectory = "Library/Application Support/Steam/steamapps/common/DiRT 3 Complete Edition"

private enum LaunchError: LocalizedError {
    case wrongApp, ambiguousFolder, missingSteam, missingRuntime, activeSession, logCreation, missingRecompData
    case invalidOption(String)

    var errorDescription: String? {
        switch self {
        case .wrongApp: "Choose the 32-bit DiRT 3 Complete Edition Mac application (.app)."
        case .ambiguousFolder: "This folder contains several DiRT 3 apps. Select one app or its own folder."
        case .missingSteam: "Open Steam and sign in, then click Play again."
        case .missingRuntime: "The compatibility runtime is missing. Replace this launcher with a complete copy."
        case .activeSession: "A compatibility session is already running. Quit it before starting DiRT 3."
        case .logCreation: "The launcher could not create its session log."
        case .missingRecompData: "Open the ZIP version in RecompLauncher to use Steam save backups."
        case .invalidOption(let option): "Unrecognized launch option: \(option)"
        }
    }
}

private func verifiedGame(at candidate: URL) throws -> URL {
    let game = candidate.resolvingSymlinksInPath().standardizedFileURL
    guard game.pathExtension.lowercased() == "app",
          let bundle = Bundle(url: game), bundle.bundleIdentifier == gameIdentifier,
          bundle.executableArchitectures?.contains(NSNumber(value: NSBundleExecutableArchitectureI386)) == true,
          let executable = bundle.executableURL, FileManager.default.isReadableFile(atPath: executable.path) else {
        throw LaunchError.wrongApp
    }
    return game
}

private func isSteamGame(_ game: URL) -> Bool {
    FileManager.default.isReadableFile(
        atPath: game.appendingPathComponent("Contents/Frameworks/libsteam_api.dylib").path
    )
}

private func selectedGame(at path: String) throws -> URL {
    guard !path.isEmpty else { throw LaunchError.wrongApp }
    let candidate = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
    if candidate.pathExtension.lowercased() == "app" {
        return try verifiedGame(at: candidate)
    }

    guard let contents = try? FileManager.default.contentsOfDirectory(
        at: candidate, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
    ) else {
        throw LaunchError.wrongApp
    }
    let games = Set(contents.lazy.filter { $0.pathExtension.lowercased() == "app" }
        .compactMap { try? verifiedGame(at: $0) })
    guard games.count <= 1 else { throw LaunchError.ambiguousFolder }
    guard let game = games.first else { throw LaunchError.wrongApp }
    return game
}

private struct LaunchOptions {
    enum Saves {
        case original, backups, importSteam
    }

    var windowed: Bool
    var skipVideos: Bool
    var adaptiveTriggers: Bool
    var saves: Saves = .original
    var liveries = true

    static func saved() -> Self {
        let defaults = UserDefaults.standard
        defaults.register(defaults: ["skipStartupVideos": true])
        return Self(windowed: defaults.bool(forKey: "runInWindow"),
                    skipVideos: defaults.bool(forKey: "skipStartupVideos"),
                    adaptiveTriggers: defaults.bool(forKey: "adaptiveTriggers"))
    }

    mutating func apply(_ argument: String) throws {
        switch argument {
        case "--windowed": windowed = true
        case "--fullscreen": windowed = false
        case "--skip-videos": skipVideos = true
        case "--play-videos": skipVideos = false
        case "--adaptive-triggers": adaptiveTriggers = true
        case "--no-adaptive-triggers": adaptiveTriggers = false
        case "--steam-save-backups": saves = .backups
        case "--import-steam-saves": saves = .importSteam
        case "--no-liveries": liveries = false
        default: throw LaunchError.invalidOption(argument)
        }
    }
}

private func gameProcess(for game: URL, options: LaunchOptions) throws -> Process {
    let steam = isSteamGame(game)
    if steam, NSRunningApplication.runningApplications(withBundleIdentifier: steamIdentifier).isEmpty {
        throw LaunchError.missingSteam
    }
    let runtime = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Mac32.app/Contents/MacOS/mac32")
    guard FileManager.default.isExecutableFile(atPath: runtime.path) else { throw LaunchError.missingRuntime }

    let child = Process()
    child.executableURL = runtime
    child.arguments = ["-v", game.path]
    var environment = ProcessInfo.processInfo.environment
    let recompData = environment["RECOMPLAUNCHER"] == "1"
        ? environment["RECOMPLAUNCHER_DATA"].flatMap { path in
            path.hasPrefix("/") ? URL(fileURLWithPath: path, isDirectory: true) : nil
        } : nil
    environment.removeValue(forKey: "MAC32_DIRT3_STEAM_SAVES")
    environment.removeValue(forKey: "MAC32_DIRT3_IMPORT_STEAM_SAVES")
    if steam, options.saves != .original {
        guard let recompData else { throw LaunchError.missingRecompData }
        let storage = recompData.appendingPathComponent("steam-saves", isDirectory: true)
        try FileManager.default.createDirectory(at: recompData, withIntermediateDirectories: true)
        environment["MAC32_DIRT3_STEAM_SAVES"] = storage.path
        if options.saves == .importSteam {
            environment["MAC32_DIRT3_IMPORT_STEAM_SAVES"] = "1"
        }
    }
    environment.removeValue(forKey: "MAC32_DIRT3_LIVERIES")
    environment.removeValue(forKey: "MAC32_DIRT3_GAME_DATA")
    if steam, options.liveries, let recompData {
        environment["MAC32_DIRT3_LIVERIES"] = recompData.appendingPathComponent("liveries").path
        environment["MAC32_DIRT3_GAME_DATA"] = game.deletingLastPathComponent().appendingPathComponent("Dirt3Data").path
    }
    environment["MAC32_DIRT3_DIRECT"] = "1"
    environment["MAC32_DIRT3_SKIP_STARTUP_VIDEOS"] = options.skipVideos ? "1" : "0"
    environment["MAC32_DIRT3_WINDOW_MODE"] = options.windowed ? "windowed" : "fullscreen"
    environment["MAC32_DIRT3_ADAPTIVE_TRIGGERS"] = options.adaptiveTriggers ? "1" : "0"
    environment.merge(DualSenseSettings.load().environment, uniquingKeysWith: { _, selection in selection })
    child.environment = environment
    child.currentDirectoryURL = game.deletingLastPathComponent()
    return child
}

private func launchFailure(_ error: Error) -> String {
    let failure = error as NSError
    let underlying = failure.userInfo[NSUnderlyingErrorKey] as? NSError
    if [failure, underlying].compactMap({ $0 }).contains(where: { $0.domain == NSPOSIXErrorDomain && $0.code == 86 }) {
        return "Rosetta is required to run the compatibility runtime."
    }
    return error.localizedDescription
}

@MainActor
@main
private final class Launcher: NSObject, NSApplicationDelegate {
    static func main() {
        let arguments = CommandLine.arguments.dropFirst()
        if let command = arguments.first {
            if command.hasPrefix("--validate-game=") {
                exit(validateSelection(path: String(command.dropFirst("--validate-game=".count))))
            }
            if command.hasPrefix("--game=") {
                exit(playDirectly(path: String(command.dropFirst("--game=".count)), options: arguments.dropFirst()))
            }
        }
        let application = NSApplication.shared
        let launcher = Launcher()
        application.delegate = launcher
        application.setActivationPolicy(.regular)
        withExtendedLifetime(launcher) { application.run() }
    }

    private static func validateSelection(path: String) -> Int32 {
        do {
            _ = try selectedGame(at: path)
            print("progress 1 Found the 32-bit Mac application.")
            return 0
        } catch {
            writeError("wrong-input game \(error.localizedDescription)")
            return 66
        }
    }

    private static func playDirectly(path: String, options: ArraySlice<String>) -> Int32 {
        do {
            var launchOptions = LaunchOptions.saved()
            for option in options { try launchOptions.apply(option) }
            let game = try selectedGame(at: path)
            if let active = NSRunningApplication.runningApplications(withBundleIdentifier: runtimeIdentifier).first {
                active.activate()
                throw LaunchError.activeSession
            }
            let child = try gameProcess(for: game, options: launchOptions)
            try child.run()
            child.waitUntilExit()
            return child.terminationReason == .uncaughtSignal
                ? 128 + child.terminationStatus : child.terminationStatus
        } catch {
            writeError(launchFailure(error))
            switch error {
            case LaunchError.wrongApp, LaunchError.ambiguousFolder: return 66
            case LaunchError.missingSteam: return 69
            default: return 1
            }
        }
    }

    private static func writeError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    private let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 500, height: 305),
        styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false
    )
    private let path = NSTextField(labelWithString: "")
    private let status = NSTextField(wrappingLabelWithString: "")
    private let play = NSButton(title: "Play", target: nil, action: nil)
    private let choose = NSButton(title: "Choose Game…", target: nil, action: nil)
    private let logs = NSButton(title: "Show Logs", target: nil, action: nil)
    private let skipVideos = NSButton(checkboxWithTitle: "Skip startup videos", target: nil, action: nil)
    private let windowed = NSButton(checkboxWithTitle: "Run in a window", target: nil, action: nil)
    private let adaptiveTriggers = NSButton(checkboxWithTitle: "Enable Adaptive Triggers", target: nil, action: nil)
    private let dualSense = NSButton(title: "DualSense Settings…", target: nil, action: nil)
    private lazy var dualSensePanel = DualSensePanel()
    private var game: URL?
    private var process: Process?
    private var lastLog: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.title = "DiRT 3 Launcher"
        window.isReleasedWhenClosed = false
        let title = NSTextField(labelWithString: "DiRT 3 Complete Edition")
        title.font = .systemFont(ofSize: 25, weight: .semibold)
        let subtitle = NSTextField(labelWithString: "Play your installed Mac copy on Apple silicon.")
        subtitle.textColor = .secondaryLabelColor
        let triggerTip = NSTextField(labelWithString: "For more noticeable effects, set Damage to Full and ABS to Off in-game.")
        triggerTip.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        triggerTip.textColor = .secondaryLabelColor
        path.lineBreakMode = .byTruncatingMiddle
        path.isSelectable = true
        status.textColor = .secondaryLabelColor
        status.maximumNumberOfLines = 3

        configure(play, #selector(startGame))
        configure(choose, #selector(chooseGame))
        configure(logs, #selector(showLogs))
        configure(dualSense, #selector(showDualSense))
        skipVideos.target = self
        skipVideos.action = #selector(saveStartupVideoPreference)
        windowed.target = self
        windowed.action = #selector(saveWindowPreference)
        windowed.toolTip = "Start in a regular macOS window. Clear this option for full screen."
        adaptiveTriggers.target = self
        adaptiveTriggers.action = #selector(saveAdaptiveTriggerPreference)
        adaptiveTriggers.toolTip = "L2 pulses when the front wheels approach lockup under hard braking. R2 pulses on shifts and stiffens with engine damage. Handle vibration follows the game's settings."
        let options = LaunchOptions.saved()
        skipVideos.state = options.skipVideos ? .on : .off
        windowed.state = options.windowed ? .on : .off
        adaptiveTriggers.state = options.adaptiveTriggers ? .on : .off
        play.keyEquivalent = "\r"
        lastLog = latestSessionLog()
        logs.isEnabled = lastLog != nil
        let actions = NSStackView(views: [logs, NSView(), choose, play])
        actions.orientation = .horizontal
        actions.spacing = 8
        let controller = NSStackView(views: [adaptiveTriggers, dualSense])
        controller.spacing = 12
        let fields = NSStackView(views: [title, subtitle, path, skipVideos, windowed, controller, triggerTip, status, actions])
        fields.orientation = .vertical
        fields.alignment = .leading
        fields.spacing = 12
        fields.setCustomSpacing(4, after: controller)
        fields.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(fields)
        window.contentView = content
        NSLayoutConstraint.activate([
            fields.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            fields.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            fields.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            path.widthAnchor.constraint(equalTo: fields.widthAnchor),
            status.widthAnchor.constraint(equalTo: fields.widthAnchor),
            actions.widthAnchor.constraint(equalTo: fields.widthAnchor),
        ])
        findGame()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func configure(_ button: NSButton, _ action: Selector) {
        button.target = self
        button.action = action
        button.bezelStyle = .rounded
        button.setContentHuggingPriority(.required, for: .horizontal)
    }

    private func findGame() {
        let saved = UserDefaults.standard.string(forKey: "gamePath").map { URL(fileURLWithPath: $0) }
        let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: gameIdentifier)
        let global = URL(fileURLWithPath: "/Applications").appendingPathComponent(gameFileName)
        let personal = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications").appendingPathComponent(gameFileName)
        let steam = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(steamGameDirectory).appendingPathComponent(gameFileName)
        let candidates = [saved, global, personal, steam, registered].compactMap { $0 }
        for candidate in candidates {
            if let found = try? verifiedGame(at: candidate) {
                select(found)
                return
            }
        }
        path.stringValue = "No supported copy selected"
        status.stringValue = "Choose the DiRT 3 application you downloaded."
        play.isEnabled = false
    }

    private func select(_ found: URL) {
        game = found
        UserDefaults.standard.set(found.path, forKey: "gamePath")
        path.stringValue = found.path
        path.toolTip = found.path
        status.stringValue = isSteamGame(found) ? "Steam edition. Keep Steam open while playing." : "Ready to play"
        play.isEnabled = true
    }

    @objc private func chooseGame() {
        let picker = NSOpenPanel()
        picker.title = "Choose DiRT 3 Complete Edition"
        picker.prompt = "Choose Game"
        picker.directoryURL = game?.deletingLastPathComponent() ?? URL(fileURLWithPath: "/Applications")
        picker.allowedContentTypes = [.applicationBundle]
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .OK, let candidate = picker.url else { return }
            do { self.select(try verifiedGame(at: candidate)) }
            catch { self.status.stringValue = error.localizedDescription }
        }
    }

    @objc private func saveStartupVideoPreference() {
        UserDefaults.standard.set(skipVideos.state == .on, forKey: "skipStartupVideos")
    }

    @objc private func saveAdaptiveTriggerPreference() {
        UserDefaults.standard.set(adaptiveTriggers.state == .on, forKey: "adaptiveTriggers")
    }

    @objc private func showDualSense() { dualSensePanel.show(attachedTo: window) }

    @objc private func saveWindowPreference() {
        UserDefaults.standard.set(windowed.state == .on, forKey: "runInWindow")
    }

    private func logsDirectory() throws -> URL {
        try FileManager.default.url(for: .libraryDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: false)
            .appendingPathComponent("Logs/DiRT 3 Launcher", isDirectory: true)
    }

    private func latestSessionLog() -> URL? {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: logsDirectory(),
                                                                      includingPropertiesForKeys: Array(keys),
                                                                      options: [.skipsHiddenFiles]) else { return nil }
        return files.compactMap { file -> (url: URL, modified: Date)? in
            guard file.pathExtension == "log",
                  let values = try? file.resourceValues(forKeys: keys),
                  values.isRegularFile == true,
                  let modified = values.contentModificationDate else { return nil }
            return (file, modified)
        }.max { $0.modified < $1.modified }?.url
    }

    @objc private func showLogs() {
        if lastLog.map({ FileManager.default.isReadableFile(atPath: $0.path) }) != true {
            lastLog = latestSessionLog()
            logs.isEnabled = lastLog != nil
        }
        if let lastLog { NSWorkspace.shared.activateFileViewerSelecting([lastLog]) }
    }

    @objc private func startGame() {
        guard let game, process == nil else { return }
        if let active = NSRunningApplication.runningApplications(withBundleIdentifier: runtimeIdentifier).first {
            active.activate()
            status.stringValue = "A compatibility session is already running."
            return
        }
        do {
            let game = try verifiedGame(at: game)
            let options = LaunchOptions(windowed: windowed.state == .on, skipVideos: skipVideos.state == .on,
                                        adaptiveTriggers: adaptiveTriggers.state == .on)
            let child = try gameProcess(for: game, options: options)
            let directory = try logsDirectory()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let log = directory.appendingPathComponent("\(UUID().uuidString).log")
            guard FileManager.default.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                throw LaunchError.logCreation
            }
            lastLog = log
            logs.isEnabled = true
            let output = try FileHandle(forWritingTo: log)
            defer { try? output.close() }

            child.standardOutput = output
            child.standardError = output
            child.terminationHandler = { [weak self] child in
                let code = child.terminationStatus
                let signaled = child.terminationReason == .uncaughtSignal
                Task { @MainActor [weak self] in self?.didStop(code: code, signaled: signaled) }
            }
            try child.run()
            process = child
            play.isEnabled = false
            choose.isEnabled = false
            skipVideos.isEnabled = false
            windowed.isEnabled = false
            adaptiveTriggers.isEnabled = false
            dualSense.isEnabled = false
            status.stringValue = "DiRT 3 is running."
        } catch {
            status.stringValue = launchFailure(error)
        }
    }

    private func didStop(code: Int32, signaled: Bool) {
        process = nil
        play.isEnabled = true
        choose.isEnabled = true
        skipVideos.isEnabled = true
        windowed.isEnabled = true
        adaptiveTriggers.isEnabled = true
        dualSense.isEnabled = true
        if signaled {
            status.stringValue = "DiRT 3 stopped on signal \(code). See the session log."
        } else if code == 78 {
            status.stringValue = "No compatibility profile matched this DiRT 3 build. See the session log."
        } else {
            status.stringValue = code == 0 ? "Ready to play" : "DiRT 3 exited with status \(code). See the session log."
        }
    }
}
