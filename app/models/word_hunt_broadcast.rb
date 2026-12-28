# frozen_string_literal: true

# Live updates for everyone watching a Word Hunt: the new word on the grid,
# the word list, the top finders and a short "X found GRACE" note.
module WordHuntBroadcast
  module_function

  def found(find)
    hunt = find.word_hunt
    stream = hunt.stream_name
    Turbo::StreamsChannel.broadcast_append_to(stream, target: "wh-found-feed",
      partial: "word_hunts/find", locals: { find: find })
    Turbo::StreamsChannel.broadcast_replace_to(stream, target: "wh-word-#{find.word}",
      partial: "word_hunts/word", locals: { word: find.word, find: find })
    return if hunt.match? # a match page keeps score on its own board

    Turbo::StreamsChannel.broadcast_replace_to(stream, target: "wh-side",
      partial: "word_hunts/side", locals: { hunt: hunt, leaders: hunt.leaderboard, found_count: hunt.finds.count })
  rescue StandardError => e
    Rails.logger.warn("[WordHunt] broadcast failed: #{e.class}: #{e.message}")
  end

  def finished(hunt, nxt)
    Turbo::StreamsChannel.broadcast_replace_to(hunt.stream_name, target: "wh-status",
      html: %(<p id="wh-status" class="wh-status is-done">Every word found! <a href="/games/word-hunt" data-turbo-action="replace">Play #{ERB::Util.h(nxt.title)} →</a></p>))
  rescue StandardError => e
    Rails.logger.warn("[WordHunt] finish broadcast failed: #{e.class}: #{e.message}")
  end
end
