# frozen_string_literal: true

# Gets the read-aloud for a game's passages from BiblioRata while the
# players are still inviting and praying, so Listen is ready when they
# reach the passage. A chapter BiblioRata is still preparing (or still
# timing verse by verse) is asked about again a little later, a few times.
class FellowshipAudioJob < ApplicationJob
  queue_as :default
  RETRY_IN = 20.seconds
  TRIES = 8

  def perform(game, attempt = 1)
    return unless BibliorataAudio.enabled?
    return unless game.open? || game.playing?

    found = {}
    waiting = false
    game.passages.each do |passage|
      next if game.audio.key?(passage.id)

      result = BibliorataAudio.for(passage)
      if result.ready?
        found[passage.id] = result.audio
      elsif result.retry?
        waiting = true
      end
    end

    if found.any?
      game.with_lock { game.update!(audio: game.audio.merge(found)) }
      FellowshipBroadcast.state(game) if game.playing?
    end
    self.class.set(wait: RETRY_IN).perform_later(game, attempt + 1) if waiting && attempt < TRIES
  end
end
