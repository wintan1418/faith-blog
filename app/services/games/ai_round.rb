# frozen_string_literal: true

module Games
  # Deals a round straight from an AI round service (Ai::Bible::PicWordRound
  # and friends): a fresh set of questions every time, nothing stored.
  class AiRound
    def initialize(service)
      @service = service
    end

    def call(**)
      { ok: true, questions: @service.call.map(&:to_h) }
    end

    def log_tag
      @service.name.demodulize
    end
  end
end
