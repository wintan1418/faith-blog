# frozen_string_literal: true

require "test_helper"

# Status round 3: the smart parts. Insights on your own status, the verse,
# label and prayer count in the viewer, the status row's order and the
# prayer-request card in Messages.
class StatusRound3Test < ActionDispatch::IntegrationTest
  setup do
    @author = create_member("sr3_author")
    @fan = create_member("sr3_fan")
    @close = create_member("sr3_close")
    @quiet = create_member("sr3_quiet")
    [ @author, @close, @quiet ].each { |u| Follow.create!(follower: @fan, following: u) }
    ConnectionRequest.insert!({ sender_id: @fan.id, receiver_id: @author.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
  end

  def payload_for(username)
    get status_viewer_path(username)
    JSON.parse(Nokogiri::HTML(response.body).at("script[data-status-viewer-target=data]").text)
  end

  test "insights: views, reactions, replies and reshares, with who did what" do
    s = @author.statuses.create!(kind: :text, body: "Grace upon grace", background: "mint")
    sign_in @fan
    post view_status_path(s), as: :json
    post react_status_path(s), params: { kind: "heart" }, as: :json
    post reply_status_path(s), params: { body: "Amen" }, as: :json
    post reshare_status_path(s), as: :json
    assert_equal s.id, Status.where(user: @fan).last.reshare_of_id

    sign_in @author
    get viewers_status_path(s), as: :json
    json = response.parsed_body
    assert_equal({ "views" => 1, "reactions" => 1, "replies" => 1, "reshares" => 1 }, json["stats"])
    assert_match(/\ADisappears in \d+h\z/, json["expires"])
    fan = json["people"].first
    assert fan["replied"]
    assert fan["reshared"]
    assert fan["reaction"].present?
  end

  test "the viewer gets a card label, a Read the chapter link and how many are praying" do
    verse = @author.statuses.create!(kind: :text, body: "Be still, and know. Psalm 46:10", background: "sunrise", card: "verse")
    ask = @author.statuses.create!(kind: :text, body: "Please pray for me: my exams", background: "evergreen", card: "pray")
    StatusReaction.create!(status: ask, user: @close, kind: "prayed")

    sign_in @fan
    statuses = payload_for(@author.username)["authors"].first["statuses"].index_by { |st| st["id"] }
    assert_equal Status::CARD_LABELS["verse"], statuses[verse.id]["cardLabel"]
    assert_equal "Psalm 46:10", statuses[verse.id]["verse"]["label"]
    assert_match %r{\A/scripture/}, statuses[verse.id]["verse"]["url"]
    assert_nil statuses[verse.id]["praying"]
    assert_equal 1, statuses[ask.id]["praying"]
    assert_nil statuses[ask.id]["verse"]
  end

  test "the status row: unseen close friends first, then newest; muted people counted, not shown" do
    @quiet.statuses.create!(kind: :text, body: "Newest", background: "mint")
    travel_to(1.hour.ago) { @close.statuses.create!(kind: :text, body: "Older", background: "mint") }
    muted = create_member("sr3_muted")
    Follow.create!(follower: @fan, following: muted)
    muted.statuses.create!(kind: :text, body: "Hidden", background: "mint")
    StatusMute.create!(user: @fan, muted: muted)
    CloseFriendship.create!(user: @fan, friend: @close)

    feed = StatusFeed.new(@fan)
    assert_equal [ @close, @quiet ], feed.others.map(&:user)
    assert_equal 1, feed.muted_count

    sign_in @fan
    get conversations_path
    assert_select "[data-testid=status-author][data-close=true]", count: 1
    assert_select ".st-strip-link", text: /Muted 1/
    assert_select "[data-testid=status-new-count]", text: "2 new"
  end

  test "a prayer request waits in Messages until you pray" do
    ask = @author.statuses.create!(kind: :text, body: "Please pray for me: my exams", background: "evergreen", card: "pray")
    sign_in @fan
    get conversations_path
    assert_select "[data-testid=status-prayer-request]", text: /sr3_author asked for prayer/
    assert_select "[data-testid=status-prayer-request][data-status-pray-url-value=?]", react_status_path(ask)

    post react_status_path(ask), params: { kind: "prayed" }, as: :json
    get conversations_path
    assert_select "[data-testid=status-prayer-request]", count: 0
  end

  test "the author hears how many are praying" do
    ask = @author.statuses.create!(kind: :text, body: "Please pray for me", background: "evergreen", card: "pray")
    [ @fan, @close ].each { |u| StatusReaction.create!(status: ask, user: u, kind: "prayed") }
    note = Notification.new(user: @author, actor: @close, notifiable: ask.reload, notification_type: :status_reaction)
    assert_match(/and 1 other are praying for you/, note.message)
  end
end
