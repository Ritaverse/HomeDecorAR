import SwiftUI

struct ModelPickerSheet: View {
    @EnvironmentObject var coordinator: PromptCoordinator
    @Environment(\.dismiss) private var dismiss
    let list: CandidateList

    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(list.items) { c in
                        Button {
                            Task { await coordinator.chooseCandidate(c) }
                            dismiss()
                        } label: { CandidateCard(candidate: c) }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("Pick a model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large, .medium])
    }
}

private struct CandidateCard: View {
    let candidate: Candidate
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: URL(string: candidate.thumbnail_url)) { phase in
                switch phase {
                case .empty: Skeleton(cornerRadius: 10)
                case .success(let img): img.resizable().scaledToFill()
                case .failure:
                    Color(.tertiarySystemFill)
                        .overlay(Image(systemName: "photo.badge.exclamationmark")
                            .foregroundStyle(.secondary))
                @unknown default: Skeleton(cornerRadius: 10)
                }
            }
            .frame(height: 110)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Text(candidate.name).font(.subheadline.weight(.medium)).lineLimit(2)
            if let attribution = candidate.attribution {
                Text(attribution).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}
