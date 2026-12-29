import SharedUI
import SwiftUI

struct LoginView: View {
    let model: LoginModel

    var body: some View {
        AuthScreen(
            systemImage: "person.fill",
            title: "Log in",
            subtitle: model.state.environment.baseURL.absoluteString
        ) {
            TextField(
                "Email",
                text: Binding(get: { model.state.email }, set: { model.receive(LoginAction.emailChanged($0)) })
            )
            .authInput(.email)
            .authField(systemImage: "envelope")
            .disabled(model.state.isLoading)

            SecureField(
                "Master password",
                text: Binding(get: { model.state.password }, set: { model.receive(LoginAction.passwordChanged($0)) })
            )
            .onSubmit { Task { await model.perform(.loginTapped) } }
            .authField(systemImage: "key")
            .disabled(model.state.isLoading)

            AuthErrorMessage(message: model.state.errorMessage)

            Button {
                Task { await model.perform(.loginTapped) }
            } label: {
                AuthButtonLabel(title: "Log in", isLoading: model.state.isLoading)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.state.isLoading)

            Button("Use a different server") {
                Task { await model.perform(.useDifferentServerTapped) }
            }
            .buttonStyle(.borderless)
            .padding(.top, 6)
            .disabled(model.state.isLoading)
        }
        .platformMinSize(width: 420, height: 480)
    }
}
