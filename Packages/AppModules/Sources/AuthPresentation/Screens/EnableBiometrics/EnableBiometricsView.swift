import SharedUI
import SwiftUI

struct EnableBiometricsView: View {
    let model: EnableBiometricsModel

    var body: some View {
        AuthScreen(
            systemImage: model.state.biometryKind.systemImageName,
            title: "Enable \(model.state.biometryKind.displayName)?",
            subtitle: "Use \(model.state.biometryKind.displayName) to unlock your vault instead of typing your master password every time."
        ) {
            if !model.state.isBiometricAvailable {
                Text("Biometric unlock isn't available on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            AuthErrorMessage(message: model.state.errorMessage)

            Button {
                Task { await model.perform(.enableTapped) }
            } label: {
                AuthButtonLabel(
                    title: "Enable \(model.state.biometryKind.displayName)", isLoading: model.state.isProcessing
                )
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!model.state.isBiometricAvailable || model.state.isProcessing)

            Button("Not Now") {
                Task { await model.perform(.skipTapped) }
            }
            .buttonStyle(.borderless)
            .padding(.top, 6)
            .disabled(model.state.isProcessing)
        }
        .platformMinSize(width: 420, height: 400)
        .task { await model.perform(.appeared) }
    }
}
