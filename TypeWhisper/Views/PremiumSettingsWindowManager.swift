import AppKit
import SwiftUI

enum PremiumSettingsDestination: String, CaseIterable, Hashable, Sendable {
    case access
    case calendarMeeting
    case correctionLearning
    case cloudSync
    case speakerWorkspace
    case pairedDevices
}

@MainActor
protocol PremiumSettingsWindowPresenting: AnyObject {
    func present(_ destination: PremiumSettingsDestination)
    func closeAll()
}

@MainActor
struct PremiumSettingsWindowDefinition {
    let title: String
    let preferredSize: CGSize
    let minimumSize: CGSize
    let accessibilityIdentifier: String
    let content: AnyView
    var onClose: (@MainActor () -> Void)? = nil
}

@MainActor
struct PremiumSettingsWindowFactories {
    typealias Factory = @MainActor () -> PremiumSettingsWindowDefinition

    let access: Factory
    let calendarMeeting: Factory
    let correctionLearning: Factory
    let cloudSync: Factory
    let speakerWorkspace: Factory
    let pairedDevices: Factory

    func makeDefinition(
        for destination: PremiumSettingsDestination
    ) -> PremiumSettingsWindowDefinition {
        switch destination {
        case .access:
            access()
        case .calendarMeeting:
            calendarMeeting()
        case .correctionLearning:
            correctionLearning()
        case .cloudSync:
            cloudSync()
        case .speakerWorkspace:
            speakerWorkspace()
        case .pairedDevices:
            pairedDevices()
        }
    }

    static var live: Self {
        let empty: Factory = {
            PremiumSettingsWindowDefinition(
                title: "Speechless",
                preferredSize: CGSize(width: 1, height: 1),
                minimumSize: CGSize(width: 1, height: 1),
                accessibilityIdentifier: "premium.window.removed",
                content: AnyView(EmptyView())
            )
        }
        return Self(
            access: empty,
            calendarMeeting: empty,
            correctionLearning: empty,
            cloudSync: empty,
            speakerWorkspace: empty,
            pairedDevices: empty
        )
    }
}

@MainActor
final class PremiumSettingsWindowManager: PremiumSettingsWindowPresenting {
    typealias WindowFactory = @MainActor (NSRect, NSWindow.StyleMask) -> NSWindow

    static let shared = PremiumSettingsWindowManager(factories: .live)

    private let factories: PremiumSettingsWindowFactories
    private let windowFactory: WindowFactory
    private let activationHandler: @MainActor () -> Void
    private var windows: [PremiumSettingsDestination: NSWindow] = [:]
    private var delegates: [PremiumSettingsDestination: AnyObject] = [:]

    init(
        factories: PremiumSettingsWindowFactories,
        windowFactory: @escaping WindowFactory = { contentRect, styleMask in
            NSWindow(
                contentRect: contentRect,
                styleMask: styleMask,
                backing: .buffered,
                defer: false
            )
        },
        activationHandler: @escaping @MainActor () -> Void = {
            NSApp.activate(ignoringOtherApps: true)
        }
    ) {
        self.factories = factories
        self.windowFactory = windowFactory
        self.activationHandler = activationHandler
    }

    func present(_ destination: PremiumSettingsDestination) {
        // Commercial Premium windows were removed from Speechless.
        _ = destination
    }

    func closeAll() {
        let openWindows = Array(windows.values)
        for window in openWindows {
            window.close()
        }
        windows.removeAll()
        delegates.removeAll()
    }

    func managedWindow(
        for destination: PremiumSettingsDestination
    ) -> NSWindow? {
        windows[destination]
    }
}

private struct PremiumSettingsWindowContent: View {
    let accessibilityIdentifier: String
    let content: AnyView

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            content
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}
