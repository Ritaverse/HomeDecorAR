import SwiftUI

struct AskUserSheet: View {
    @EnvironmentObject var coordinator: PromptCoordinator
    @Environment(\.dismiss) private var dismiss
    let ask: AskUser

    var body: some View {
        VStack(spacing: 16) {
            Capsule().frame(width: 36, height: 5).foregroundStyle(.tertiary).padding(.top, 8)
            Text(ask.question)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 8) {
                ForEach(ask.options) { option in
                    Button {
                        Task { await coordinator.answer(askID: ask.id, optionID: option.id) }
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(option.label).font(.body.weight(.medium))
                            if let detail = option.detail {
                                Text(detail).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium])
    }
}
