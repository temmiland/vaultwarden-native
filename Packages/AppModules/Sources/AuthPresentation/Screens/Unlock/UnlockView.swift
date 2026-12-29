import SharedUI
import SwiftUI

struct UnlockView: View {
    let model: UnlockModel

    var body: some View {
        AuthScreen(systemImage: "lock.fill", title: "Welcome back", subtitle: model.state.account.email) {
            if model.state.isBiometricAvailable {
                Button {
                    Task { await model.perform(.unlockWithBiometricsTapped) }
                } label: {
                    AuthButtonLabel(
                        title: "Unlock with \(model.state.biometryKind.displayName)",
                        systemImage: model.state.biometryKind.systemImageName
                    )
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.state.isLoading)

                AuthDivider()
            }

            if model.state.isPinAvailable {
                SecureField(
                    "PIN",
                    text: Binding(get: { model.state.pin }, set: { model.receive(UnlockAction.pinChanged($0)) })
                )
                .onSubmit { Task { await model.perform(.unlockWithPinTapped) } }
                .authField(systemImage: "number")
                .disabled(model.state.isLoading)

                Button {
                    Task { await model.perform(.unlockWithPinTapped) }
                } label: {
                    AuthButtonLabel(title: "Unlock with PIN")
                }
                .secondaryAuthButton(model.state.isBiometricAvailable)
                .disabled(model.state.isLoading)

                AuthDivider()
            }

            SecureField(
                "Master password",
                text: Binding(get: { model.state.password }, set: { model.receive(UnlockAction.passwordChanged($0)) })
            )
            .onSubmit { Task { await model.perform(.unlockWithPasswordTapped) } }
            .authField(systemImage: "key")
            .disabled(model.state.isLoading)

            AuthErrorMessage(message: model.state.errorMessage)

            Button {
                Task { await model.perform(.unlockWithPasswordTapped) }
            } label: {
                AuthButtonLabel(title: "Unlock", isLoading: model.state.isLoading)
            }
            .secondaryAuthButton(model.state.isBiometricAvailable || model.state.isPinAvailable)
            .keyboardShortcut(.defaultAction)
            .disabled(model.state.isLoading)

            Button("Log out") {
                Task { await model.perform(.logoutTapped) }
            }
            .buttonStyle(.borderless)
            .padding(.top, 6)
        }
        .platformMinSize(width: 420, height: 520)
        .task { await model.perform(.appeared) }
    }
}

private extension View {
    /// Only the first available unlock method is emphasized.
    @ViewBuilder
    func secondaryAuthButton(_ isSecondary: Bool) -> some View {
        if isSecondary {
            buttonStyle(.bordered).controlSize(.large)
        } else {
            buttonStyle(.borderedProminent).controlSize(.large)
        }
    }
}
