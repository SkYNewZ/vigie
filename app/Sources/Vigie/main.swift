import AppKit

let app = NSApplication.shared
let arguments = CommandLine.arguments
switch arguments.dropFirst().first {
case "--render" where arguments.count > 2:
    let render = try Render(folder: URL(filePath: arguments[2]), logos: Array(arguments.dropFirst(3)))
    try render.desk()
    try render.states()
    try render.glance()
    try render.strip()
    try render.bubbles()
case "--check":
    app.setActivationPolicy(.accessory)
    Task { await Check().run() }
    app.run()
default:
    let port = ProcessInfo.processInfo.environment["VIGIE_PORT"].flatMap(UInt16.init).map(Int.init) ?? 4777
    guard Seat.take(port: port) else { exit(0) }
    let delegate = AppDelegate(port: port)
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
