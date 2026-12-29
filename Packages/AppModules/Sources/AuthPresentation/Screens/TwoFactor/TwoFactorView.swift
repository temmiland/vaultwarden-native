import SharedUI
import SwiftUI

struct TwoFactorView: View {
    let model: TwoFactorModel

    var body: some View {
        AuthScreen(
            systemImage: "checkmark.shield.fill",
            title: "Two-step login",
            subtitle: model.state.acceptsAuthenticatorCode
                ? "Enter the code from your authenticator app."
                : "This account has no authenticator app set up. Add one in the web vault to sign in here."
        ) {
            unsupportedProvidersNotice

            if model.state.acceptsAuthenticatorCode {
                codeEntry
            }

            Button("Cancel") {
                Task { await model.perform(.cancelTapped) }
            }
            .buttonStyle(.borderless)
            .padding(.top, 6)
            .disabled(model.state.isLoading)
        }
        .platformMinSize(width: 420, height: 480)
    }

    @ViewBuilder
    private var codeEntry: some View {
        TextField(
            "6-digit code",
            text: Binding(get: { model.state.code }, set: { model.receive(TwoFactorAction.codeChanged($0)) })
        )
        .authInput(.code)
        .onSubmit { Task { await model.perform(.submitTapped) } }
        .authField(systemImage: "number")
        .disabled(model.state.isLoading)

        AuthErrorMessage(message: model.state.errorMessage)

        Button {
            Task { await model.perform(.submitTapped) }
        } label: {
            AuthButtonLabel(title: "Verify", isLoading: model.state.isLoading)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .disabled(model.state.isLoading)
    }

    private var unsupportedProvidersNotice: some View {
        let others = model.state.providers.filter { !$0.isSupported }
        return Group {
            if !others.isEmpty {
                Text("Not supported in this app: " + others.map(\.displayName).joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}
