import SwiftUI

/// Speaker detection is not part of Speechless.
struct SpeakerDetectionToggle: View {
    @Binding var isOn: Bool
    var isDisabled = false
    var descriptionKey: String.LocalizationValue = "speakers.toggle.description"

    var body: some View {
        EmptyView()
    }
}
