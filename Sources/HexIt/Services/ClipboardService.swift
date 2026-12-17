import AppKit

@MainActor
enum ClipboardService {
    private(set) static var lastInternalChangeCount: Int = NSPasteboard.general.changeCount

    static func copy(_ string: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
        lastInternalChangeCount = pasteboard.changeCount
    }

    static func currentString() -> String? {
        NSPasteboard.general.string(forType: .string)
    }
}
