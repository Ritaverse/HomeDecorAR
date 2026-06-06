import Foundation

/// Server-Sent Event payloads streamed from the backend `/decorate` endpoint.
/// One JSON object per `data:` line. The `kind` discriminator selects the variant.
enum DecorateEvent: Decodable {
    case status(String)
    case askUser(AskUser)
    case candidates(CandidateList)
    case generationStarted(GenerationJob)
    case generationProgress(jobID: String, progress: Double)
    case finalize(Finalize)
    case error(String)

    private enum CodingKeys: String, CodingKey { case kind }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(String.self, forKey: .kind)
        let single = try decoder.singleValueContainer()
        switch kind {
        case "status":              self = .status(try Wrap<String>(from: decoder).message)
        case "ask_user":            self = .askUser(try single.decode(AskUserWrap.self).ask_user)
        case "candidates":          self = .candidates(try single.decode(CandidatesWrap.self).candidates)
        case "generation_started":  self = .generationStarted(try single.decode(GenStartedWrap.self).job)
        case "generation_progress":
            let w = try single.decode(GenProgressWrap.self)
            self = .generationProgress(jobID: w.job_id, progress: w.progress)
        case "finalize":            self = .finalize(try single.decode(FinalizeWrap.self).finalize)
        case "error":               self = .error(try Wrap<String>(from: decoder).message)
        default: throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Unknown kind \(kind)")
        }
    }
}

struct Wrap<T: Decodable>: Decodable { let message: T }
private struct AskUserWrap: Decodable { let ask_user: AskUser }
private struct CandidatesWrap: Decodable { let candidates: CandidateList }
private struct GenStartedWrap: Decodable { let job: GenerationJob }
private struct GenProgressWrap: Decodable { let job_id: String; let progress: Double }
private struct FinalizeWrap: Decodable { let finalize: Finalize }

struct AskUser: Identifiable, Decodable {
    let id: String
    let question: String
    let options: [Option]
    struct Option: Identifiable, Decodable, Hashable {
        let id: String
        let label: String
        let detail: String?
    }
}

struct Candidate: Identifiable, Decodable, Hashable {
    let id: String
    let name: String
    let thumbnail_url: String
    let download_url: String
    let suggested_scale_meters: Float?
    let attribution: String?
}

struct CandidateList: Identifiable, Decodable {
    var id: String { request_id }
    let request_id: String
    let items: [Candidate]
}

struct GenerationJob: Identifiable, Decodable {
    var id: String { job_id }
    let job_id: String
    let prompt: String
    let estimated_seconds: Int
}

struct Finalize: Decodable {
    let model_url: String
    let display_name: String
    let suggested_scale_meters: Float?
}

/// Outbound request body.
struct DecorateRequest: Encodable {
    let prompt: String
    let conversation_id: String
    let user_choice: UserChoice?
}

struct UserChoice: Encodable {
    let ask_user_id: String?
    let chosen_option_id: String?
    let chosen_candidate_id: String?
}
