import SwiftUI

struct GenerationProgressView: View {
    @EnvironmentObject var coordinator: PromptCoordinator
    @Environment(\.dismiss) private var dismiss
    let job: GenerationJob

    var body: some View {
        VStack(spacing: 20) {
            Capsule().frame(width: 36, height: 5).foregroundStyle(.tertiary).padding(.top, 8)
            Image(systemName: "sparkles").font(.system(size: 44)).foregroundStyle(.tint)
            Text("Generating 3D model").font(.headline)
            Text("\u{201C}\(job.prompt)\u{201D}")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            ProgressView(value: coordinator.generationProgress)
                .progressViewStyle(.linear)
                .padding(.horizontal, 32)

            Text("Estimated \(job.estimated_seconds)s")
                .font(.footnote).foregroundStyle(.secondary)

            Button("Cancel") {
                coordinator.cancel()
                dismiss()
            }
            .padding(.top, 4)
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(true)
    }
}
