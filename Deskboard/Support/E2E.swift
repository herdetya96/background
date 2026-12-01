import Foundation

/// Log diagnostik untuk tes end-to-end di CI (`Deskboard --e2e`). Tidak aktif saat dipakai biasa.
enum E2E {
    static let enabled = CommandLine.arguments.contains("--e2e")

    static func log(_ message: @autoclosure () -> String) {
        guard enabled else { return }
        print("E2E \(message())")
        fflush(stdout)
    }
}
