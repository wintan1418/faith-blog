# frozen_string_literal: true

# /games/word-hunt: the live, shared word search. Members trace a word (tap
# the first letter, then the last); a real one is marked for everyone.
class WordHuntsController < ApplicationController
  before_action :authenticate_user!, except: :show
  member_rate_limit to: 120, within: 10.minutes, only: :find, name: "word-hunt-find", json: true,
                    message: "That's a lot of tries. Take a breath and look again."

  # Open to everyone: an invited friend sees the live puzzle, then joins to play.
  def show
    remember_guest unless user_signed_in?
    @hunt = WordHunt.current
    @finds = @hunt.finds.includes(:user).order(:created_at).to_a
    @leaders = @hunt.leaderboard
  end

  # POST /games/word-hunt/find  { hunt_id, from: [r, c], to: [r, c] }
  def find
    hunt = WordHunt.find(params[:hunt_id])
    return find_in_match(hunt) if hunt.match?
    return render(json: { ok: false, message: "This puzzle is finished. A new one is up!" }, status: :gone) if hunt.finished?

    letters, cells = hunt.line(Array(params[:from]), Array(params[:to]))
    word = letters && hunt.word_for(letters)
    return render(json: { ok: false, message: "Not one of the words. Keep looking!" }) unless word

    found = hunt.finds.create(user: current_user, word: word, cells: cells)
    unless found.persisted?
      by = hunt.finds.find_by(word: word)&.user&.display_name || "someone"
      return render(json: { ok: false, message: "#{word} was already found by #{by}." })
    end

    Seeds.word_found(found)
    WordHuntBroadcast.found(found)
    finish_if_done(hunt)
    render json: { ok: true, word: word, message: "You found #{word}! +#{Seeds.points_for('word_hunt')} seeds" }
  end

  private

  # A live match's grid: only its two players, only while the race is on,
  # and the point goes to the match instead of seeds.
  def find_in_match(hunt)
    duel = hunt.quiz_duel
    return render(json: { ok: false, message: "This match is over." }) unless duel.race_open_for?(current_user)

    letters, cells = hunt.line(Array(params[:from]), Array(params[:to]))
    word = letters && hunt.word_for(letters)
    return render(json: { ok: false, message: "Not one of the words. Keep looking!" }) unless word

    found = hunt.finds.create(user: current_user, word: word, cells: cells)
    unless found.persisted?
      by = hunt.finds.find_by(word: word)&.user_id == current_user.id ? "you" : duel.opponent_of(current_user).display_name
      return render(json: { ok: false, message: "#{word} was already found by #{by}." })
    end

    WordHuntBroadcast.found(found)
    duel.word_found!(found)
    render json: { ok: true, word: word, message: "You found #{word}! +1" }
  end

  def remember_guest
    ShareReferral.capture(cookies: cookies, post: nil, ref: params[:ref], ip: request.remote_ip) if params[:ref].present?
    store_location_for(:user, word_hunt_path)
  end

  def finish_if_done(hunt)
    return unless hunt.finds.count >= hunt.words.size

    hunt.update!(finished_at: Time.current)
    nxt = WordHunt::Generator.create!
    WordHuntBroadcast.finished(hunt, nxt)
  end
end
