import SwiftUI

/// The iOS companion promotion was removed from Speechless.
struct IOSCompanionPromoView: View {
    let appStoreURL: URL
    let onOpenAppStore: () -> Void
    let onDismiss: () -> Void

    var body: some View { EmptyView() }
}
