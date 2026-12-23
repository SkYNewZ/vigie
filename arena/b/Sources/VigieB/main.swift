import AppKit

MainActor.assumeIsolated {
    let arguments = CommandLine.arguments
    if arguments.contains("--check") {
        Check.run()
        exit(0)
    }
    if let index = arguments.firstIndex(of: "--render"), arguments.count > index + 1 {
        let directory = URL(filePath: arguments[index + 1])
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        Render.states(to: directory.appending(path: "states.png"))
        Render.strip(to: directory.appending(path: "strip.png"))
        Render.desk(to: directory.appending(path: "desk.png"))
        exit(0)
    }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
