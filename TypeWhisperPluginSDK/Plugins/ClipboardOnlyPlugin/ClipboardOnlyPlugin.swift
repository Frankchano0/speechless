import Foundation
import TypeWhisperPluginSDK

@objc(ClipboardOnlyPlugin)
final class ClipboardOnlyPlugin: NSObject, ActionPlugin, @unchecked Sendable {
    static let pluginId = "com.frank.typewhisper.clipboard-only"
    static let pluginName = "Clipboard Only"
    let actionName = "Copy to Clipboard"
    let actionId = "copy-to-clipboard"
    let actionIcon = "doc.on.clipboard"

    required override init() { super.init() }
    func activate(host: HostServices) {}
    func deactivate() {}

    func execute(input: String, context: ActionContext) async throws -> ActionResult {
        guard !input.isEmpty else {
            return ActionResult(success: false, message: "没有可复制的转写内容")
        }
        return ActionResult(success: true, message: "已复制到剪贴板", url: input,
                            icon: "doc.on.clipboard.fill", displayDuration: 0.7)
    }
}
