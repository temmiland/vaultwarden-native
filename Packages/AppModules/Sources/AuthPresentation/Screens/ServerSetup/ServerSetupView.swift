import SharedUI
import SwiftUI

struct ServerSetupView: View {
    let model: ServerSetupModel

    var body: some View {
        AuthScreen(
            systemImage: "server.rack",
            title: "Connect to your server",
            subtitle: "Enter the base URL of your self-hosted Vaultwarden instance."
        ) {
            TextField(
                "https://vault.example.com",
                text: Binding(get: { model.state.urlText }, set: { model.receive(ServerSetupAction.urlTextChanged($0)) })
            )
            .authInput(.url)
            .onSubmit { Task { await model.perform(.continueTapped) } }
            .authField(systemImage: "globe")

            AuthErrorMessage(message: model.state.errorMessage)

            Button {
                Task { await model.perform(.continueTapped) }
            } label: {
                AuthButtonLabel(title: "Continue")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .platformMinSize(width: 420, height: 400)
    }
}
