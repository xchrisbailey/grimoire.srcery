import SwiftUI

/// Presents `PhoneDiscardPrompt` requests via a native SwiftUI alert.
struct PhoneDiscardAlert: ViewModifier {
    let prompt: PhoneDiscardPrompt

    func body(content: Content) -> some View {
        content
            .alert(
                alertTitle,
                isPresented: Binding(
                    get: { prompt.current != nil },
                    set: { if !$0 { prompt.resolve(false) } }
                ),
                presenting: prompt.current
            ) { _ in
                Button("Keep Editing", role: .cancel) {
                    prompt.resolve(false)
                }
                Button("Discard Changes", role: .destructive) {
                    prompt.resolve(true)
                }
            } message: { request in
                Text(alertMessage(for: request))
            }
            .onDisappear {
                prompt.resolve(false)
            }
    }

    private var alertTitle: String {
        switch prompt.current?.kind {
        case .refusal(_, let name):
            DiscardPromptCopy.title(for: name)
        case .loss(let name):
            DiscardPromptCopy.lossTitle(for: name)
        case nil:
            ""
        }
    }

    private func alertMessage(for request: PhoneDiscardPrompt.Request) -> String {
        switch request.kind {
        case .refusal(let refusal, let name):
            DiscardPromptCopy.detail(for: refusal, name: name)
        case .loss:
            DiscardPromptCopy.lossDetail()
        }
    }
}
