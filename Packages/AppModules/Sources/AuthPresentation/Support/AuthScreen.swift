import SwiftUI

/// Shared look of every signed-out screen: symbol badge, title, explanation, then the controls.
/// Content is centered, and scrolls once the keyboard or large text leaves too little room.
struct AuthScreen<Content: View>: View {
    let systemImage: String
    let title: String
    let subtitle: String?
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 32) {
                    header
                    VStack(spacing: 14) { content }
                }
                .frame(maxWidth: 400)
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            #if os(iOS)
                .scrollDismissesKeyboard(.interactively)
            #endif
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 84, height: 84)
                .background(.tint.opacity(0.15), in: Circle())
                .padding(.bottom, 10)
                .accessibilityHidden(true)
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// Full-width label that keeps the button's size while its action is running.
struct AuthButtonLabel: View {
    let title: String
    var systemImage: String?
    var isLoading = false

    var body: some View {
        Group {
            if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
        }
        .fontWeight(.semibold)
        .opacity(isLoading ? 0 : 1)
        .overlay { if isLoading { ProgressView().controlSize(.small) } }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

struct AuthErrorMessage: View {
    let message: String?

    var body: some View {
        if let message {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct AuthDivider: View {
    var body: some View {
        HStack(spacing: 12) {
            line
            Text("or").font(.footnote).foregroundStyle(.secondary)
            line
        }
    }

    private var line: some View {
        Rectangle().fill(.quaternary).frame(height: 1)
    }
}

enum AuthInputKind { case url, email, code }

extension View {
    /// Filled input field with a leading symbol.
    func authField(systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            textFieldStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// iOS otherwise capitalizes and corrects addresses. Has no effect on macOS.
    @ViewBuilder
    func authInput(_ kind: AuthInputKind) -> some View {
        #if os(iOS)
            switch kind {
            case .url: keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            case .email: keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            case .code: keyboardType(.numberPad)
            }
        #else
            autocorrectionDisabled()
        #endif
    }
}
