public struct Backoff: Sendable {
    private var delay = 1.0
    private var next = -Double.infinity

    public init() {}

    public mutating func isDue(_ now: Double) -> Bool {
        guard now >= next else { return false }
        next = now + delay
        delay = min(60, delay * 2)
        return true
    }

    public mutating func reset() { self = Backoff() }
}
