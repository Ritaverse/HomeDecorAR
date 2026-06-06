import SwiftUI

struct PromptInputView: View {
    @EnvironmentObject var coordinator: PromptCoordinator
    @StateObject private var speech = SpeechRecognizer()
    @State private var text: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("Describe what to place…", text: $text, axis: .vertical)
                .lineLimit(1...3)
                .textFieldStyle(.plain)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .onChange(of: speech.transcript) { _, new in
                    if speech.isRecording { text = new }
                }

            Button {
                Task { await speech.toggle() }
            } label: {
                Image(systemName: speech.isRecording ? "mic.fill" : "mic")
                    .foregroundStyle(speech.isRecording ? .red : .primary)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }

            Button {
                send()
            } label: {
                Image(systemName: "arrow.up")
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(text.isEmpty ? Color.gray : Color.accentColor, in: Circle())
            }
            .disabled(text.isEmpty || coordinator.isWorking)
        }
    }

    private func send() {
        let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        focused = false
        if speech.isRecording { speech.stop() }
        text = ""
        Task { await coordinator.submit(prompt: prompt) }
    }
}
