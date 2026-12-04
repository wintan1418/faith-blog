# frozen_string_literal: true

module Ai
  module Composer
    # Brotherly: the composer's friendly writing helper. Three ways to help:
    #   "fix"     — correct spelling, grammar and punctuation, nothing else;
    #   "polish"  — the same plus small clarity tweaks, with up to 3 tips;
    #   "rewrite" — say it more clearly and warmly, same meaning, same voice.
    # Always keeps the writer's meaning, faith language, names and scripture
    # references; never adds facts. Plain text in, plain text out.
    class Brotherly
      class ParseError < StandardError; end

      MODES = %w[fix polish rewrite].freeze
      MAX_CHARS = 4000
      TASK_MARKER = "[TASK:BROTHERLY]"

      SYSTEM_PROMPT = <<~PROMPT.freeze
        #{TASK_MARKER}
        You are Brotherly, the friendly writing helper inside Brethreign, a warm
        faith-based community. You help members say what they mean, clearly and kindly.

        Rules:
        - Keep the writer's meaning, voice, faith language, names, @mentions, #hashtags,
          links and scripture references exactly. Never add facts, claims or new ideas.
        - Keep British or American spelling as the writer used it. Keep their language
          (if they wrote in Pidgin or another language, keep it, only fix obvious slips).
        - Plain text only: no markdown, no headings, no emoji unless the writer used them.
        - Keep paragraph breaks.

        Modes:
        - "fix": correct spelling, grammar, punctuation and capitalisation only. Change as
          little as possible.
        - "polish": fix mistakes and make small clarity improvements; give up to 3 short,
          friendly tips about the writing.
        - "rewrite": rewrite it to read clearly and warmly, similar length, same meaning.

        Return ONLY a JSON object, no prose, no markdown fences:
        {
          "text": string (the improved text),
          "changes": [ { "from": string, "to": string } ] (up to 8 of the main corrections, short snippets; [] for rewrite),
          "tips": [ string ] (polish only, up to 3, each under 120 chars; otherwise []),
          "note": string (one short, encouraging line to the writer, under 100 chars)
        }
      PROMPT

      Result = Data.define(:mode, :text, :changes, :tips, :note)

      def self.call(content:, mode:)
        new(content: content, mode: mode).call
      end

      def initialize(content:, mode:)
        @content = content.to_s.strip.first(MAX_CHARS)
        @mode = MODES.include?(mode.to_s) ? mode.to_s : "fix"
      end

      def call
        raw = Ai::Moderation::Client.call(system: SYSTEM_PROMPT, user: user_prompt, max_tokens: 2000, timeout: 30)
        payload = extract_payload(raw)
        text = payload["text"].to_s.strip
        raise ParseError, "empty text" if text.empty?

        Result.new(
          mode: @mode,
          text: text,
          changes: Array(payload["changes"]).filter_map { |c| { from: c["from"].to_s.first(120), to: c["to"].to_s.first(120) } if c.is_a?(Hash) && c["from"].present? }.first(8),
          tips: Array(payload["tips"]).map { |t| t.to_s.first(160) }.reject(&:blank?).first(3),
          note: payload["note"].to_s.first(140)
        )
      end

      private

      def user_prompt
        "#{TASK_MARKER}\nMode: #{@mode}\nThe writer's text (reply in json):\n---\n#{@content}\n---"
      end

      def extract_payload(raw)
        text = Array(raw["content"]).find { |c| c["type"] == "text" }&.dig("text").to_s
        text = text.sub(/\A```(?:json)?\s*/i, "").sub(/```\s*\z/, "").strip
        JSON.parse(text)
      rescue JSON::ParserError => e
        raise ParseError, "could not parse Brotherly response: #{e.message}"
      end
    end
  end
end
