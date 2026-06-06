import Foundation
import SwiftUI

/// Drives the prompt → search/generate → finalize flow by consuming SSE events
/// from the backend and surfacing UI sheets when Claude needs user input.
@MainActor
final class PromptCoordinator: ObservableObject {
    @Published var statusLine: String?
    @Published var askUser: AskUser?
    @Published var candidates: CandidateList?
    @Published var generation: GenerationJob?
    @Published var generationProgress: Double = 0
    @Published var finalizedURL: URL?
    @Published var finalizedScale: Float?
    @Published var isWorking: Bool = false
    @Published var lastError: String?

    private let conversationID = UUID().uuidString
    private var streamTask: Task<Void, Never>?

    func submit(prompt: String) async {
        await consume(request: DecorateRequest(prompt: prompt,
                                               conversation_id: conversationID,
                                               user_choice: nil))
    }

    func answer(askID: String, optionID: String) async {
        askUser = nil
        await consume(request: DecorateRequest(prompt: "",
                                               conversation_id: conversationID,
                                               user_choice: .init(ask_user_id: askID,
                                                                  chosen_option_id: optionID,
                                                                  chosen_candidate_id: nil)))
    }

    func chooseCandidate(_ candidate: Candidate) async {
        candidates = nil
        statusLine = "Downloading \(candidate.name)…"
        do {
            let url = try await ModelDownloader.download(URL(string: candidate.download_url)!)
            finalizedScale = candidate.suggested_scale_meters
            finalizedURL = url
            statusLine = nil
        } catch {
            lastError = error.localizedDescription
            statusLine = "Download failed"
        }
    }

    func cancel() {
        streamTask?.cancel()
        streamTask = nil
        isWorking = false
        statusLine = nil
    }

    private func consume(request: DecorateRequest) async {
        cancel()
        isWorking = true
        statusLine = "Thinking…"
        finalizedURL = nil

        streamTask = Task {
            do {
                for try await event in await DecorateAPI.shared.stream(request: request) {
                    switch event {
                    case .status(let msg):
                        statusLine = msg
                    case .askUser(let ask):
                        askUser = ask
                        statusLine = nil
                    case .candidates(let list):
                        candidates = list
                        statusLine = nil
                    case .generationStarted(let job):
                        generation = job
                        generationProgress = 0
                        statusLine = "Generating (~\(job.estimated_seconds)s)…"
                    case .generationProgress(_, let p):
                        generationProgress = p
                    case .finalize(let f):
                        await downloadFinal(f)
                    case .error(let msg):
                        lastError = msg
                        statusLine = nil
                    }
                }
            } catch {
                lastError = error.localizedDescription
                statusLine = nil
            }
            isWorking = false
        }
    }

    private func downloadFinal(_ f: Finalize) async {
        guard let remote = URL(string: f.model_url) else { return }
        statusLine = "Downloading \(f.display_name)…"
        do {
            let local = try await ModelDownloader.download(remote)
            finalizedScale = f.suggested_scale_meters
            finalizedURL = local
            statusLine = nil
            generation = nil
        } catch {
            lastError = error.localizedDescription
            statusLine = nil
        }
    }
}
