import Foundation
import SafariServices

/// Carries what background.js says to the app, and nothing else: `SoundReport` lets only numbers through. macOS starts it for each message; it
/// keeps nothing.
final class Messenger: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let thanks = NSExtensionItem()
        thanks.userInfo = [SFExtensionMessageKey: ["ok": true]]
        defer { context.completeRequest(returningItems: [thanks]) }
        guard let said = (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey], let report = SoundReport(said),
              let data = try? JSONEncoder().encode(report),
              // No such mailbox: the app is not running.
              let mailbox = CFMessagePortCreateRemote(nil, SoundReport.mailbox as CFString) else { return }
        CFMessagePortSendRequest(mailbox, 0, data as CFData, 0.5, 0, nil, nil)
    }
}
