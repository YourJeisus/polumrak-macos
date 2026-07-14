import Darwin
import Foundation

/// Prevents two copies from independently controlling the same display.
final class AppInstanceLock: @unchecked Sendable {
    static let shared = AppInstanceLock()

    let isPrimary: Bool
    private var fileDescriptor: Int32 = -1

    private init() {
        let path = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("app.polumrak.Polumrak.lock")
        let descriptor = open(
            path,
            O_CREAT | O_RDWR | O_CLOEXEC,
            S_IRUSR | S_IWUSR
        )

        guard descriptor >= 0,
              flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            if descriptor >= 0 {
                close(descriptor)
            }
            isPrimary = false
            return
        }

        fileDescriptor = descriptor
        isPrimary = true
    }

    deinit {
        guard fileDescriptor >= 0 else { return }
        flock(fileDescriptor, LOCK_UN)
        close(fileDescriptor)
    }
}
