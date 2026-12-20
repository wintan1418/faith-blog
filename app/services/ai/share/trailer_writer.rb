# frozen_string_literal: true

module Ai
  module Share
    # Reads a breath and writes a short trailer for sharing it elsewhere: two
    # to four lines that make a reader want to open the link. The link and
    # "Come and see." are added by ShareTrailer#share_text, so the model
    # writes neither. Without an Anthropic key (or with the AI stub on) the
    # breath's own opening is used, so the feature never breaks.
    class TrailerWriter
      class Error < StandardError; end

      MODEL = "claude-opus-5-5"
      MAX_TOKENS = 4_000 # thinking counts against it; the trailer itself is short
      TIMEOUT = 45
      TEXT_LIMIT = 24_000
      MAX_CHARS = 420

      SYSTEM_PROMPT = <<~PROMPT.freeze
        [TASK:SHARE_TRAILER]
        You write the trailer a member posts when sharing a breath (a post) from
        Brethreign, a social network built on Christian values and open to
        everyone, to WhatsApp or Snapchat status, Instagram stories or X. The
        reader scrolls past in a second; the trailer has to make them stop and
        open the link.

        Read the whole breath, find its central idea or its sharpest line, and
        write a trailer of 2 to 4 short lines (at most 320 characters in all):
        - Lead with a hook taken from the breath itself: its strongest image,
          contrast, question or claim. Use its own words where they are good.
        - Tease, don't summarise: leave the reader wanting the rest.
        - Say only what the breath says. Never invent facts, quotes, numbers or
          promises. Quote scripture only if the breath does.
        - Plain, warm, confident English for a global audience. No church
          jargon, no clichés ("you won't believe", "must read", "game changer"),
          no hashtags, no emoji, no em dashes, no markdown, no quotation marks
          around the whole trailer.
        - Put each line on its own line. The last line may point the reader to
          the rest in words ("The rest is below.").
        - Do not include a link, and do not write "Come and see": both are
          added after your text.
        Reply with the trailer text only.
      PROMPT

      def self.call(post) = new(post).call

      def initialize(post)
        @post = post
      end

      # => { body:, model: }
      def call
        return fallback if offline?

        raw = Ai::Moderation::Providers::Anthropic
                .new(model: MODEL, api_key: ENV["ANTHROPIC_API_KEY"], timeout: TIMEOUT)
                .call(system: SYSTEM_PROMPT, user: user_prompt, max_tokens: MAX_TOKENS)
        body = clean(Array(raw["content"]).filter_map { |c| c["text"] if c["type"] == "text" }.join)
        raise Error, "the model returned no trailer" if body.blank?

        { body: body, model: raw["model"].presence || MODEL }
      rescue Ai::Moderation::Client::Error, Timeout::Error, SystemCallError, IOError, SocketError => e
        raise Error, e.message
      end

      def user_prompt
        [ "Title: #{plain_title}", "", "Breath:", plain_text.truncate(TEXT_LIMIT, separator: " ") ].join("\n")
      end

      private

      def offline?
        ENV["ANTHROPIC_API_KEY"].to_s.strip.empty? || Ai::Moderation::Client.stub?
      end

      def plain_title = @post.title.to_s.unicode_normalize(:nfkc).strip

      def plain_text = @post.content.to_plain_text.to_s.unicode_normalize(:nfkc).strip

      # The breath's opening sentences, for when no model is available.
      def fallback
        sentences = plain_text.split(/(?<=[.!?])\s+/)
        opening = sentences.each_with_object([]) { |s, out| out << s if (out.join(" ").length + s.length) < 240 }
        body = opening.join(" ").presence || plain_text.truncate(240, separator: " ")
        { body: clean([ plain_title, body ].compact_blank.join("\n")), model: "fallback" }
      end

      def clean(text)
        text = text.to_s.strip
        text = text.delete_prefix('"').delete_suffix('"') if text.start_with?('"') && text.end_with?('"')
        text = text.gsub(%r{https?://\S+}, "").gsub(/[ \t]*[—–][ \t]*/, ", ")
        text = text.gsub(/^\s*come and see\.?\s*$/i, "").gsub(/\n{3,}/, "\n\n")
        text.lines.map(&:strip).join("\n").strip.truncate(MAX_CHARS, separator: " ")
      end
    end
  end
end
