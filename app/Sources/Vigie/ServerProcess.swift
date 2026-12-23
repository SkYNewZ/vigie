import Foundation

@MainActor
final class ServerProcess {
    private var process: Process?
    var isRunning: Bool { process?.isRunning == true }

    func start(port: Int) -> String? {
        let files = FileManager.default
        let home = files.homeDirectoryForCurrentUser.path
        let built = Bundle.main.object(forInfoDictionaryKey: "VigieNode") as? String ?? ""
        // An upgrade of Node can remove the version the app was built with.
        let candidates = [
            built, "/opt/homebrew/bin/node", "/usr/local/bin/node", "\(home)/.volta/bin/node",
        ]
        guard let node = candidates.first(where: files.isExecutableFile) else {
            return "Node.js est introuvable"
        }
        let repo = Bundle.main.object(forInfoDictionaryKey: "VigieRepo") as? String ?? ""
        let script = "\(repo)/core/server.mjs"
        guard files.fileExists(atPath: script) else { return "Le serveur Vigie est introuvable" }

        let child = Process()
        child.executableURL = URL(filePath: node)
        child.arguments = [script]
        child.currentDirectoryURL = URL(filePath: repo)
        child.environment = ProcessInfo.processInfo.environment.merging(["PORT": String(port)]) { $1 }
        child.standardInput = FileHandle.nullDevice
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        do { try child.run() } catch { return "Le serveur n’a pas démarré" }
        process = child
        return nil
    }

    func stop() {
        guard let process, process.isRunning else { return }
        process.terminate()
        process.waitUntilExit()
    }
}
