import Foundation

// One app per server port. The lock dies with its owner, and a second copy of the app at another path,
// which macOS would happily launch, meets the same lock.
enum Seat {
    static let taken = Notification.Name("fr.skynewz.vigie.taken")

    static func take(port: Int) -> Bool {
        let folder = URL.applicationSupportDirectory.appending(path: "Vigie")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let path = folder.appending(path: "\(port).lock").path
        let lock = open(path, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard lock < 0, errno == EWOULDBLOCK else { return true }
        DistributedNotificationCenter.default().postNotificationName(
            taken, object: String(port), userInfo: nil, deliverImmediately: true)
        return false
    }
}
