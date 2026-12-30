# frozen_string_literal: true

module Games
  # The Bible Quiz round: N questions filtered by theme + difficulty,
  # preferring questions this member hasn't seen lately. Always served
  # straight from the pool (widening the difficulty if it's short, never the
  # theme). AI generation happens in BibleQuizTopUpJob, never on this
  # request, except one last-resort call when the pool has nothing at all for
  # the filter. A theme with fewer questions than the round length gives a
  # shorter round and says so, rather than mixing in other themes.
  class QuizRound < PoolRound
    def call(user:, params:)
      theme = params[:theme].to_s.presence
      theme = nil unless theme.nil? || Ai::Bible::QuizGenerator::THEMES.key?(theme)
      difficulty = difficulty_from(params)
      length = length_from(params)
      filter = { user: user, theme: theme, difficulty: difficulty }

      rows = BibleQuizQuestion.serve_round(**filter, count: length)
      rows = generate_last_resort(theme, difficulty, filter, length) if rows.empty? && !Ai::Moderation::Client.stub?

      BibleQuizTopUpJob.enqueue_once(theme: theme, difficulty: difficulty) if BibleQuizQuestion.needs_top_up?(**filter, length: length)

      theme_name = theme&.titleize
      if theme && rows.empty?
        return { ok: false, theme: theme, difficulty: difficulty,
                 error: "We're still writing questions on #{theme_name}. Try again in a minute, or pick another theme." }
      end

      questions = serve(user, rows)
      notice = if theme && rows.size < length
        "Only #{rows.size} #{"question".pluralize(rows.size)} on #{theme_name} so far. More are being written, so play again soon for a full round."
      end
      { ok: true, questions: questions, theme: theme, difficulty: difficulty, notice: notice }.compact
    end

    private

    # Nothing to play at all (fresh install / every question retired / a theme
    # not written yet): one synchronous batch on that theme so the player isn't
    # stuck. Provider HTTP timeout is 12s (Ai::Moderation::Providers::Base::DEFAULT_TIMEOUT).
    def generate_last_resort(theme, difficulty, filter, length)
      begin
        BibleQuizQuestion.import_from_generator!(Ai::Bible::QuizGenerator.call(theme: theme, difficulty: difficulty))
      rescue StandardError => e
        Rails.logger.warn("[QuizGenerator] #{e.class}: #{e.message}")
      end
      BibleQuizQuestion.serve_round(**filter, count: length)
    end
  end
end
