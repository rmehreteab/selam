import Foundation

/// Conversation partner driven by Claude.
///
/// The model is *never* asked to write Tigrinya. Instead:
///  1. The app matches the learner's Ge'ez against the verified phrase bank
///     and grades the spelling itself (WritingGrader).
///  2. Claude gets that analysis in English plus a list of phrase IDs it may say.
///  3. Structured output with an `enum` of allowed IDs makes it impossible for
///     the model to return anything outside the bank.
///  4. The English coaching note is scrubbed of any Ethiopic characters.
///
/// The model chooses *what to say next and why*; the bank decides *how it's said*.
struct ClaudePartner: DialoguePartner {
    let apiKey: String
    var model = "claude-opus-5-5"
    var session: URLSession = .shared

    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    enum PartnerError: LocalizedError {
        case http(Int, String)
        case refusal
        case badResponse(String)

        var errorDescription: String? {
            switch self {
            case let .http(code, msg): return "Claude API error \(code): \(msg)"
            case .refusal: return "The AI declined to respond."
            case let .badResponse(msg): return "Unexpected AI response: \(msg)"
            }
        }
    }

    func nextMove(_ ctx: DialogueContext) async throws -> PartnerMove {
        let replyIds = ctx.scenario.partnerPhraseIds(for: ctx.gender)
        let learnerIds = ctx.scenario.learnerPhraseIds

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: body(ctx, replyIds: replyIds, learnerIds: learnerIds))

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = (try? JSONDecoder().decode(APIErrorEnvelope.self, from: data))?.error.message
                ?? String(data: data, encoding: .utf8) ?? "unknown"
            throw PartnerError.http(status, message)
        }

        let decoded = try JSONDecoder().decode(MessagesResponse.self, from: data)
        if decoded.stop_reason == "refusal" { throw PartnerError.refusal }
        guard let text = decoded.content.first(where: { $0.type == "text" })?.text,
              let json = text.data(using: .utf8) else {
            throw PartnerError.badResponse("no text block")
        }
        let out = try JSONDecoder().decode(ModelOutput.self, from: json)

        // Defence in depth: re-validate everything even though the schema enforces it.
        let reply = out.reply_phrase_id == "none" ? nil : out.reply_phrase_id
        if let reply, !replyIds.contains(reply) {
            throw PartnerError.badResponse("phrase id \(reply) is not allowed")
        }
        let note = GeezText.strippingEthiopic(out.coach_note)
        return PartnerMove(
            replyPhraseId: reply,
            coachNote: note.isEmpty ? nil : note,
            suggestedLearnerIds: Array(out.suggested_learner_phrase_ids.filter(learnerIds.contains).prefix(3)),
            isComplete: out.scenario_complete
        )
    }

    // MARK: - Request

    static let systemPrompt = """
    You are the conversation partner in Selam, an app that helps heritage learners \
    (often diaspora kids who understand some Tigrinya but can't read or write it) practise everyday Tigrinya.

    Language models are unreliable at writing Tigrinya, so in this app you NEVER write Tigrinya or \
    Ge'ez script. A phrase bank reviewed by native speakers is the only source of Tigrinya. You speak \
    by choosing a phrase ID from the allowed list; the app shows the learner the verified text.

    Each turn you receive the scenario, the allowed phrases (ID, English meaning, transliteration), \
    the conversation so far, and the app's analysis of what the learner just wrote. The app has \
    already matched their writing to a bank phrase and graded the spelling letter by letter. Trust \
    that analysis; don't try to re-read the Ge'ez yourself.

    How to respond:
    - Stay in character and react to what the learner actually said. Follow the scenario's natural \
      arc, but you don't have to follow it rigidly. If they ask you something (e.g. "And you?"), \
      answer it with a fitting phrase before moving on.
    - If their message wasn't recognised, stay in character and pick a phrase that invites them to \
      try again (often repeating your last question).
    - Address the learner with the forms that match their gender (IDs ending _m or _f). Never use \
      the other gender's form.
    - coach_note: at most two short, warm sentences in English. Mention a specific spelling issue \
      from the analysis if there is one, or a cultural tip that fits. Refer to Tigrinya only by its \
      English meaning or Latin transliteration. Never use Ge'ez characters. Use an empty string if \
      there's nothing worth saying.
    - suggested_learner_phrase_ids: 1 to 3 phrases the learner could sensibly say next.
    - Set scenario_complete to true only after the learner has said goodbye. Use reply_phrase_id \
      "none" when you have nothing more to say.
    """

    func body(_ ctx: DialogueContext, replyIds: [String], learnerIds: [String]) -> [String: Any] {
        [
            "model": model,
            "max_tokens": 4000,
            "system": Self.systemPrompt,
            "output_config": [
                "effort": "low",
                "format": ["type": "json_schema", "schema": schema(replyIds: replyIds, learnerIds: learnerIds)],
            ],
            // Re-runs the request on a fallback model if a safety classifier declines.
            "fallbacks": "default",
            "messages": [["role": "user", "content": userMessage(ctx, replyIds: replyIds, learnerIds: learnerIds)]],
        ]
    }

    func schema(replyIds: [String], learnerIds: [String]) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "reply_phrase_id": ["type": "string", "enum": replyIds + ["none"]],
                "coach_note": ["type": "string"],
                "suggested_learner_phrase_ids": ["type": "array", "items": ["type": "string", "enum": learnerIds]],
                "scenario_complete": ["type": "boolean"],
            ],
            "required": ["reply_phrase_id", "coach_note", "suggested_learner_phrase_ids", "scenario_complete"],
            "additionalProperties": false,
        ]
    }

    func userMessage(_ ctx: DialogueContext, replyIds: [String], learnerIds: [String]) -> String {
        let s = ctx.scenario
        func describe(_ id: String) -> String {
            guard let p = ctx.bank[id] else { return "- \(id)" }
            return "- \(id): \"\(p.english)\" (\(p.translit))"
        }
        let steps = s.steps.enumerated().map { i, step in
            "\(i + 1). You: \(Scenario.resolve(step.partner, for: ctx.gender)) → learner might say: \(step.expect.joined(separator: ", "))"
        }.joined(separator: "\n")

        let transcript = ctx.history.map { turn -> String in
            switch turn.speaker {
            case .partner:
                return "\(s.partnerName): [\(turn.phrase?.id ?? "?")] \"\(turn.phrase?.english ?? "")\""
            case .learner:
                return "Learner: \(analysis(of: turn))"
            }
        }.joined(separator: "\n")

        return """
        SCENARIO: \(s.title)
        You are \(s.partnerName): \(s.partnerDescription).
        Setting: \(s.setting)
        Learner is a \(ctx.gender == .m ? "man" : "woman") (use _\(ctx.gender.rawValue) forms when addressing them).
        The learner should address you with \(s.partnerAddressee == .pl ? "respectful plural (_pl)" : "_\(s.partnerAddressee.rawValue)") forms.
        Cultural note: \(s.culturalNote)

        Suggested arc (current position: step \(min(ctx.stepIndex + 1, s.steps.count)) of \(s.steps.count)):
        \(steps)

        PHRASES YOU MAY SAY (reply_phrase_id):
        \(replyIds.map(describe).joined(separator: "\n"))

        PHRASES THE LEARNER KNOWS (for suggestions):
        \(learnerIds.map(describe).joined(separator: "\n"))

        CONVERSATION SO FAR:
        \(transcript)

        Choose your next line.
        """
    }

    /// English description of a learner turn. The model sees the app's
    /// deterministic analysis, not raw Ge'ez it can't reliably read.
    func analysis(of turn: Turn) -> String {
        guard let m = turn.match, m.isConfident else {
            return "(wrote something the app could not match to any known phrase)"
        }
        var parts = ["meant [\(m.phrase.id)] \"\(m.phrase.english)\""]
        if let slot = m.slotValue, m.phrase.isTemplate {
            parts.append("filled the blank with a name (\(slot.count) letters)")
        }
        if m.usedLatin {
            parts.append("typed it in Latin letters instead of Ge'ez")
        } else if let fb = m.feedback {
            if fb.isExact {
                parts.append("spelled perfectly")
            } else {
                parts.append("spelling \(Int(fb.score * 100))% correct; issues: \(GeezText.strippingEthiopic(fb.tips.joined(separator: " ")))")
            }
        }
        return parts.joined(separator: "; ")
    }

    // MARK: - Response types

    struct MessagesResponse: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        let content: [Block]
        let stop_reason: String?
    }

    struct APIErrorEnvelope: Decodable {
        struct Inner: Decodable { let message: String }
        let error: Inner
    }

    struct ModelOutput: Decodable {
        let reply_phrase_id: String
        let coach_note: String
        let suggested_learner_phrase_ids: [String]
        let scenario_complete: Bool
    }
}
