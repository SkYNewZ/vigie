import AppKit

let app = NSApplication.shared
let arguments = CommandLine.arguments
switch arguments.dropFirst().first {
case "--render" where arguments.count > 2:
    let render = Render(folder: URL(filePath: arguments[2]))
    try render.states()
    try render.strip()
    try render.bubbles()
    try render.desk()
case "--check":
    app.setActivationPolicy(.accessory)
    Task { await Check().run() }
    app.run()
default:
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
