# frozen_string_literal: true

require "test_helper"

# Fellowship through the pages: invite by name or to anyone, join, every
# step as JSON, answers private until both lock in, the card and the alerts.
class FellowshipTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @ada, @tola, @mark, @stranger = %w[fl_ada fl_tola fl_mark fl_stranger].map { |name| create_member(name) }
    [ @tola, @mark ].each { |u| ConnectionRequest.new(sender: @ada, receiver: u, status: :accepted).save!(validate: false) }
    @tola.update_column(:last_seen_at, 30.seconds.ago)
    @mark.update_column(:last_seen_at, 2.hours.ago)
  end

  def step(game, name, as:, **params)
    sign_in as
    post public_send("#{name}_fellowship_game_path", game), params: params, as: :json
    assert_response :success
    response.parsed_body
  end

  test "faces on the start screen are real pictures" do
    @tola.profile.avatar.attach(io: File.open(Dir[Rails.root.join("test/fixtures/files/*.{png,jpg}")].first), filename: "t.png", content_type: "image/png")
    sign_in @ada
    get fellowship_path
    assert_select "img.fl-face-img[src*='/rails/active_storage/']"
    assert_no_match(/src="#</, response.body)
  end

  test "the start screen lists connections, today's themes and anyone" do
    sign_in @ada
    get fellowship_path
    assert_response :success
    assert_select "[data-testid=fellowship-start]"
    assert_select ".fl-person-name", text: "fl_tola"
    assert_select ".fl-person-seen.is-online", text: "Online"
    assert_select ".fl-person-seen", text: "2h ago"
    assert_select ".fl-person-name", text: "Anyone"
    assert_select "input[name=theme]", count: Fellowship::Passages.themes.size + 1
    assert_select "[data-fellowship-start-target=label]", text: "Invite fl_tola"

    get games_path
    assert_select "[data-testid=games-fellowship][href=?]", fellowship_path
  end

  test "an invite by name tells only them; anyone pings the lobby and buzzes recent brethren" do
    sign_in @ada
    assert_difference -> { @tola.notifications.fellowship_invite.count } => 1 do
      post fellowship_games_path, params: { with: @tola.id, theme: "peace" }
    end
    game = FellowshipGame.last
    assert_redirected_to fellowship_game_path(game)
    assert_equal @tola, game.invitee
    assert_equal "peace", game.theme
    assert_equal fellowship_game_path(game), @tola.notifications.fellowship_invite.last.target_path

    # A second tap goes back to the one waiting.
    assert_no_difference -> { FellowshipGame.count } do
      post fellowship_games_path, params: { with: @tola.id, theme: "peace" }
    end

    # Someone who isn't a connection can't be invited by name.
    assert_no_difference -> { FellowshipGame.count } do
      post fellowship_games_path, params: { with: @stranger.id }
    end
    assert_redirected_to fellowship_path

    assert_difference -> { @mark.notifications.fellowship_invite.count } => 1 do
      perform_enqueued_jobs(only: FellowshipInviteJob) { post fellowship_games_path, params: { with: "anyone", theme: "surprise" } }
    end
    open = FellowshipGame.last
    assert_nil open.invitee
    assert_includes FellowshipGame.waiting, open
  end

  test "a whole game through the JSON steps, with answers kept private" do
    sign_in @ada
    post fellowship_games_path, params: { with: "anyone", theme: "abiding" }
    game = FellowshipGame.last

    sign_in @tola
    get fellowship_game_path(game)
    assert_response :success
    assert_select "[data-controller=fellowship]"
    post join_fellowship_game_path(game)
    assert game.reload.playing?

    # Someone else may not look in.
    sign_in @stranger
    get fellowship_game_path(game, format: :json)
    assert_response :not_found

    step(game, :amen, as: @tola)
    body = step(game, :amen, as: @ada)
    assert body["state"]["round"]["amen"]["done"]

    listen = step(game, :listen, as: @ada)
    assert listen["ok"]
    assert listen["state"]["round"]["listen"]["at"].present?

    3.times do |i|
      step(game, :read, as: @ada)
      step(game, :read, as: @tola)
      step(game, :answer, as: @ada, text: "Ada's own words, round #{i}, much fruit")

      sign_in @tola
      get fellowship_game_path(game, format: :json)
      refute_includes response.body, "Ada's own words", "nothing of Ada's answer before Tola locks in"
      assert response.parsed_body["round"]["locked"]["other"]

      body = step(game, :answer, as: @tola, text: "Tola saw much fruit too")
      reveal = body["state"]["round"]["reveal"]
      assert_includes reveal["theirs"].map(&:first).join, "Ada's own words"
      assert_includes reveal["mine"].select { |_, mark| mark == "both" }.map(&:first), "much fruit"

      step(game, :react, as: @tola, reaction: "unseen")
      step(game, :next, as: @ada)
      step(game, :next, as: @tola)
    end
    assert game.reload.finished?

    body = step(game, :prayer, as: @tola, text: "Pray for my exams")
    assert_equal "Pray for my exams", body["state"]["summary"]["my_prayer"]
    sign_in @ada
    get fellowship_game_path(game, format: :json)
    assert_equal "Pray for my exams", response.parsed_body["summary"]["their_prayer"]
    assert_difference -> { @tola.notifications.fellowship_prayed.count } => 1 do
      step(game, :prayed, as: @ada)
    end

    post again_fellowship_game_path(game)
    fresh = FellowshipGame.last
    assert_redirected_to fellowship_game_path(fresh)
    assert_equal @tola, fresh.invitee
  end

  test "a shared card's link remembers who sent it before sign-in" do
    assert ShareReferral.sharer_for(@ada.username)
    get fellowship_path(ref: @ada.username)
    assert_redirected_to new_user_session_path
    assert cookies[InviteAttribution::COOKIE.to_s].present?
  end

  test "leaving early, and cancelling an invite" do
    sign_in @ada
    post fellowship_games_path, params: { with: @tola.id, theme: "hope" }
    game = FellowshipGame.last
    sign_in @tola
    post join_fellowship_game_path(game)
    body = step(game, :leave, as: @tola)
    assert_equal "finished", body["state"]["status"]
    assert_equal @tola.id, body["state"]["left_by_id"]

    sign_in @ada
    post fellowship_games_path, params: { with: "anyone", theme: "hope" }
    waiting = FellowshipGame.last
    post cancel_fellowship_game_path(waiting)
    assert waiting.reload.cancelled?
  end
end
