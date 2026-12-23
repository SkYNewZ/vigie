import AppKit

let arguments = CommandLine.arguments
let port = ProcessInfo.processInfo.environment["VIGIE_PORT"].flatMap(Int.init) ?? 4777

if let flag = arguments.firstIndex(of: "--render"), arguments.count > flag + 1 {
    _ = NSApplication.shared
    Render.all(into: URL(filePath: arguments[flag + 1]), port: port)
} else {
    let app = NSApplication.shared
    let delegate = Overlay(port: port)
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
