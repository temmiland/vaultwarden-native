import SwiftUI

public extension View {
    /// For values that must be stored exactly as typed. iOS otherwise capitalizes and corrects them.
    func exactTextInput() -> some View {
        #if os(iOS)
            textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
            autocorrectionDisabled()
        #endif
    }

    /// Keeps a failed save visible above the form without scrolling. An alert of the presenting
    /// view would only appear after the sheet has closed.
    func formErrorBanner(_ message: String?) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if let message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.bar)
            }
        }
    }
}
