# frozen_string_literal: true

module Ai
  # The shared way an AI game round asks for its questions: one call with room
  # for five questions, a markdown fence stripped, the JSON parsed, and another
  # try when the reply comes back broken.
  #
  # A round class includes it and defines SYSTEM_PROMPT, `user_prompt`,
  # `reply_error` (the error class it raises) and `reply_name` (how the error
  # message names the round).
  module RoundReply
    # A round is five questions with explanations: the default 600-token reply
    # cut it off mid-JSON (Nov 2026). Ask for room, and try once more if the
    # reply still comes back broken.
    REPLY_TOKENS = 2500

    private

    def fetch_payload(attempts: 2)
      raw = Ai::Moderation::Client.call(system: self.class::SYSTEM_PROMPT, user: user_prompt, max_tokens: REPLY_TOKENS)
      extract_payload(raw)
    rescue reply_error
      attempts -= 1
      retry if attempts.positive?
      raise
    end

    def extract_payload(raw)
      text = Array(raw["content"]).find { |c| c["type"] == "text" }&.dig("text").to_s
      text = text.sub(/\A```(?:json)?\s*/i, "").sub(/```\s*\z/, "").strip
      JSON.parse(text)
    rescue JSON::ParserError => e
      raise reply_error, "could not parse #{reply_name} response: #{e.message} — body: #{text}"
    end
  end
end
