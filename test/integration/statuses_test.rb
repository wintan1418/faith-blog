# frozen_string_literal: true

require "test_helper"

class StatusesTest < ActionDispatch::IntegrationTest
  PHOTO = Rails.root.join("test/fixtures/files/status-photo.jpg")

  setup do
    @author = create_member("sti_author")
    @friend = create_member("sti_friend")   # connected
    @fan = create_member("sti_fan")         # follows only
    @stranger = create_member("sti_stranger")
    ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: @author.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
    Follow.create!(follower: @fan, following: @author)
  end

  def text_status(**attrs)
    @author.statuses.create!(kind: :text, body: "Grateful for today", background: "sunrise", **attrs)
  end

  def json_post(path, params = {})
    post path, params: params, as: :json
  end

  test "guests are sent to sign in" do
    s = text_status
    get new_status_path
    assert_redirected_to new_user_session_path
    get status_viewer_path(@author.username)
    assert_redirected_to new_user_session_path
    post react_status_path(s), params: { kind: "heart" }, as: :json
    assert_response :unauthorized
  end

  test "create a text status" do
    sign_in @author
    get new_status_path
    assert_response :success
    assert_select "button[data-testid=status-card-pray]"

    assert_difference -> { @author.statuses.count }, 1 do
      post statuses_path, params: { status: { kind: "text", body: "Morning all", background: "mint", font: "bold", audience: "followers", card: "" } }
    end
    s = @author.statuses.last
    assert_redirected_to status_viewer_path(@author.username, status: s.id)
    assert_equal [ "mint", "bold", nil ], [ s.background, s.font, s.card ]
  end

  test "create a photo status: re-encoded, metadata stripped, size recorded" do
    sign_in @author
    post statuses_path, params: { status: { kind: "photo", body: "Sunday lunch", audience: "connections",
                                            image: fixture_file_upload(PHOTO, "image/jpeg") } }
    s = @author.statuses.last
    assert s.kind_photo?
    assert s.image.attached?
    assert_equal "image/webp", s.image.blob.content_type
    assert_equal [ 800, 600 ], [ s.image_width, s.image_height ]
    assert s.placeholder.start_with?("data:image/webp")
    stored = Vips::Image.new_from_buffer(s.image.download, "")
    assert_empty stored.get_fields.grep(/exif|GPS/i)
  end

  test "a bad photo shows the form again with a message" do
    sign_in @author
    Dir.mktmpdir do |dir|
      path = File.join(dir, "x.jpg")
      File.write(path, "not an image")
      post statuses_path, params: { status: { kind: "photo", audience: "followers", image: Rack::Test::UploadedFile.new(path, "image/jpeg") } }
    end
    assert_response :unprocessable_entity
    assert_match "photo we can use", response.body
  end

  test "the inbox shows the strip with unseen, then seen" do
    s = text_status
    sign_in @fan
    get conversations_path
    assert_select "[data-testid=status-strip] a[data-testid=status-author][data-unseen=true]", 1
    post view_status_path(s), as: :json
    assert_response :no_content
    get conversations_path
    assert_select "[data-testid=status-strip] a[data-testid=status-author][data-unseen=false]", 1
    assert_equal 1, s.reload.views_count
    # The feed no longer carries the strip.
    get feed_path
    assert_select "[data-testid=status-strip]", false
  end

  test "the viewer page carries only what the viewer may see" do
    text_status(audience: :connections)
    sign_in @fan
    get status_viewer_path(@author.username)
    assert_redirected_to conversations_path

    sign_in @friend
    get status_viewer_path(@author.username)
    assert_response :success
    payload = JSON.parse(Nokogiri::HTML(response.body).at("script[data-status-viewer-target=data]").text)
    assert_equal [ @author.username ], payload["authors"].map { |a| a["username"] }
    author = payload["authors"].first
    assert author["canReply"]
    assert_nil author["statuses"].first["views"], "viewers never see the view count"
  end

  test "direct requests for a status outside the audience are refused" do
    s = text_status(audience: :connections)
    sign_in @stranger
    post react_status_path(s), params: { kind: "heart" }, as: :json
    assert_response :not_found
    post view_status_path(s), as: :json
    assert_response :not_found
    post reply_status_path(s), params: { body: "hi" }, as: :json
    assert_response :not_found
    assert_equal 0, s.status_reactions.count
  end

  test "react: one per person, toggles, and one alert per status for the author" do
    s = text_status
    sign_in @fan
    json_post react_status_path(s), kind: "prayed"
    assert_equal "prayed", response.parsed_body["mine"]
    json_post react_status_path(s), kind: "heart"
    assert_equal "heart", response.parsed_body["mine"]
    assert_equal 1, s.reload.reactions_count
    json_post react_status_path(s), kind: "heart"
    assert_nil response.parsed_body["mine"]
    assert_equal 0, s.reload.reactions_count

    sign_in @friend
    json_post react_status_path(s), kind: "rooting"
    notes = @author.notifications.where(notification_type: :status_reaction)
    assert_equal 1, notes.count
    assert_equal @friend.id, notes.first.actor_id
    assert_match(/rooting for you/, notes.first.message_text(emoji: false))

    json_post react_status_path(s), kind: "nope"
    assert_response :unprocessable_entity
  end

  test "reply: connections only, lands in the inbox quoting the status" do
    s = text_status
    sign_in @fan
    json_post reply_status_path(s), body: "Amen!"
    assert_response :unprocessable_entity
    assert_match(/Connect with/, response.parsed_body["error"])

    sign_in @friend
    assert_difference -> { Message.count }, 1 do
      json_post reply_status_path(s), body: "So true!"
    end
    message = Message.last
    assert_equal @friend, message.sender
    assert_equal "So true!", message.body
    assert_equal s, message.status
    assert_equal "Grateful for today", message.status_quote["text"]
    assert_equal "sunrise", message.status_quote["bg"]
    assert_includes message.conversation.participants, @author

    # The chat shows it as a quote card: "You · Status" for the author, opening the status.
    sign_in @author
    get conversation_path(message.conversation)
    assert_select "a.msg-stq[href=?]", status_viewer_path(@author.username, status: s.id) do
      assert_select ".msg-stq-name", text: "You · Status"
      assert_select ".msg-stq-snippet", text: "Grateful for today"
      assert_select ".msg-stq-card[data-st-bg=sunrise]"
    end
    assert_select ".msg-body", text: "So true!"

    # Once the status is gone the card stays, without the link.
    s.destroy
    assert_nil message.reload.status
    get conversation_path(message.conversation)
    assert_select "div.msg-stq.is-gone .msg-stq-snippet", text: "Grateful for today"
    assert_select "a.msg-stq", 0
  end

  test "reply to a photo status quotes it with a thumbnail" do
    sign_in @author
    post statuses_path, params: { status: { kind: "photo", body: "The lake", audience: "followers",
                                            image: Rack::Test::UploadedFile.new(PHOTO, "image/jpeg") } }
    s = @author.statuses.last
    sign_in @friend
    json_post reply_status_path(s), body: "Beautiful"
    message = Message.last
    assert_equal "photo", message.status_quote["kind"]
    assert message.status_quote["placeholder"].start_with?("data:image/webp")
    get conversation_path(message.conversation)
    assert_select ".msg-stq .msg-stq-name", text: "#{@author.display_name} · Status"
    assert_select ".msg-stq img.msg-stq-thumb"
  end

  test "reshare: followers' statuses only, with the author's say-so" do
    s = text_status
    sign_in @fan
    assert_difference -> { @fan.statuses.count }, 1 do
      json_post reshare_status_path(s), audience: "close_friends"
    end
    copy = @fan.statuses.last
    assert response.parsed_body["ok"]
    assert_equal [ "text", "Grateful for today", "sunrise", "close_friends", @author ],
                 [ copy.kind, copy.body, copy.background, copy.audience, copy.reshared_from ]

    # A reshare of the reshare still credits the first author.
    Follow.create!(follower: @stranger, following: @fan)
    copy.update_columns(audience: Status.audiences[:followers])
    sign_in @stranger
    json_post reshare_status_path(copy)
    assert_equal @author, @stranger.statuses.last.reshared_from

    # Not your own, not close friends / connections statuses, not when turned off.
    sign_in @author
    json_post reshare_status_path(s)
    assert_match(/your own/, response.parsed_body["error"])

    sign_in @fan
    connections_only = text_status(audience: :connections)
    sign_in @friend
    json_post reshare_status_path(connections_only)
    assert_match(/shared with followers/, response.parsed_body["error"])

    @author.update!(status_reshares_allowed: false)
    sign_in @fan
    assert_no_difference -> { Status.count } do
      json_post reshare_status_path(s)
    end
    assert_match(/doesn't allow reshares/, response.parsed_body["error"])

    # Someone who can't see it gets nothing.
    sign_in @stranger
    json_post reshare_status_path(s)
    assert_response :not_found
  end

  test "reshare a photo status: its own copy of the picture" do
    sign_in @author
    post statuses_path, params: { status: { kind: "photo", body: "The lake", audience: "followers",
                                            image: Rack::Test::UploadedFile.new(PHOTO, "image/jpeg") } }
    s = @author.statuses.last
    sign_in @fan
    json_post reshare_status_path(s)
    copy = @fan.statuses.last
    assert copy.image.attached?
    refute_equal s.image.blob.id, copy.image.blob.id
    assert_equal [ s.image_width, s.image_height, "The lake" ], [ copy.image_width, copy.image_height, copy.body ]
  end

  test "the viewer says who may reshare and whose status a reshare came from" do
    s = text_status
    sign_in @fan
    json_post reshare_status_path(s)
    sign_in @friend
    Follow.create!(follower: @friend, following: @fan)
    get status_viewer_path(@fan.username)
    payload = JSON.parse(css_select("script[data-status-viewer-target=data]").first.text)
    fan = payload["authors"].find { |a| a["username"] == @fan.username }
    assert fan["canReshare"]
    assert_equal @author.display_name, fan["statuses"].first["resharedFrom"]
    assert fan["statuses"].first["reshareable"]
  end

  test "reply turned off by the author" do
    s = text_status
    @author.update!(status_replies_allowed: false)
    sign_in @friend
    json_post reply_status_path(s), body: "Hello"
    assert_match(/turned off replies/, response.parsed_body["error"])
  end

  test "viewers list is the author's only" do
    s = text_status
    sign_in @fan
    post view_status_path(s), as: :json
    get viewers_status_path(s), as: :json
    assert_response :not_found

    sign_in @author
    get viewers_status_path(s), as: :json
    assert_equal 1, response.parsed_body["count"]
    assert_equal [ "sti_fan" ], response.parsed_body["people"].map { |p| p["username"] }
  end

  test "delete your own; not someone else's" do
    s = text_status
    sign_in @fan
    delete status_path(s), as: :json
    assert_response :not_found
    assert Status.exists?(s.id)

    sign_in @author
    delete status_path(s), as: :json
    assert_response :success
    refute Status.exists?(s.id)
  end

  test "report reaches the moderators, and an admin can remove the status" do
    s = text_status
    sign_in @fan
    assert_difference -> { Report.where(reportable: s).count }, 1 do
      json_post report_status_path(s), reason: "Spam or a scam"
    end

    admin = create_member("sti_admin", role: :super_admin)
    sign_in admin
    get admin_statuses_path
    assert_response :success
    assert_match "Reported", response.body
    post remove_admin_status_path(s)
    assert s.reload.removed_at
    assert Report.where(reportable: s).all?(&:resolved?)
    assert @author.notifications.where(notification_type: :content_removed, notifiable: s).exists?
  end

  test "non-admins can't remove" do
    s = text_status
    sign_in @fan
    post remove_admin_status_path(s)
    assert_nil s.reload.removed_at
  end

  test "mute takes someone off your strip; unmute brings them back" do
    text_status
    sign_in @fan
    post status_mutes_path(user_id: @author.id), as: :json
    get conversations_path
    assert_select "a[data-testid=status-author]", 0
    delete status_mute_path(@author.id)
    get conversations_path
    assert_select "a[data-testid=status-author]", 1
  end

  test "close friends list and reply setting" do
    sign_in @author
    get status_settings_path
    assert_response :success
    post close_friends_path(user_id: @friend.id)
    assert @author.close_friends.include?(@friend)
    delete close_friend_path(@friend.id)
    refute @author.reload.close_friends.include?(@friend)

    patch status_settings_path, params: { status_replies_allowed: "0" }
    refute @author.reload.status_replies_allowed?
    assert @author.status_reshares_allowed?, "a setting left out of the request stays as it was"
    patch status_settings_path, params: { status_replies_allowed: "1", status_reshares_allowed: "0" }
    assert @author.reload.status_replies_allowed?
    refute @author.status_reshares_allowed?
    get status_settings_path
    assert_select "input[type=checkbox][name=status_reshares_allowed]:not([checked])"
  end

  test "a soundtrack and start point are saved and reach the viewer" do
    sign_in @author
    get new_status_path
    assert_select "button[data-testid=status-track-worship-holy-ground]"
    assert_select ".st-emoji-pop template[data-emoji-picker-template]", 1 # the emoji picker isn't built until opened
    post statuses_path, params: { status: { kind: "text", body: "Peace 🕊️", background: "evergreen", audience: "followers",
                                            soundtrack_key: "worship-holy-ground", soundtrack_start: "12" } }
    s = @author.statuses.last
    assert_equal [ "worship-holy-ground", 12, "Peace 🕊️" ], [ s.soundtrack_key, s.soundtrack_start, s.body ]

    get status_viewer_path(@author.username)
    payload = JSON.parse(Nokogiri::HTML(response.body).at("script[data-status-viewer-target=data]").text)
    status = payload["authors"].first["statuses"].first
    assert_equal "/status-tracks/worship-holy-ground.mp3", status["track"]["url"]
    assert_equal 12, status["trackStart"]
  end

  test "unknown soundtracks are refused" do
    sign_in @author
    post statuses_path, params: { status: { kind: "text", body: "Hi", background: "mint", audience: "followers", soundtrack_key: "../../etc/passwd" } }
    assert_response :unprocessable_entity
  end

  test "a song link becomes a Now listening card; other hosts are refused" do
    sign_in @author
    SongLink.stub(:get, ->(*) { { title: "Way Maker", author_name: "Sinach" }.to_json }) do
      Rails.cache.clear
      post statuses_path, params: { status: { kind: "text", body: "On repeat", background: "night", audience: "followers",
                                              song_url: "https://open.spotify.com/track/7" } }
    end
    s = @author.statuses.last
    assert_equal [ "Way Maker", "Sinach" ], [ s.song_title, s.song_artist ]
    get status_viewer_path(@author.username)
    song = JSON.parse(Nokogiri::HTML(response.body).at("script[data-status-viewer-target=data]").text)["authors"].first["statuses"].first["song"]
    assert_equal({ "url" => "https://open.spotify.com/track/7", "title" => "Way Maker", "artist" => "Sinach", "service" => "Spotify",
                  "youtubeId" => nil, "start" => 0 }, song)

    assert_no_difference -> { Status.count } do
      post statuses_path, params: { status: { kind: "text", body: "x", background: "night", audience: "followers", song_url: "https://evil.example/x" } }
    end
    assert_match "Spotify, Apple Music, YouTube or Audiomack", response.body
  end

  test "every soundtrack file exists, is small, and has its licence recorded" do
    catalogue = YAML.load_file(Rails.root.join("config/status_tracks.yml"))["tracks"]
    assert_operator catalogue.size, :>=, 12
    assert_equal StatusTrack::MOODS.sort, catalogue.map { |t| t["mood"] }.uniq.sort
    catalogue.each do |t|
      path = Rails.root.join("public/status-tracks/#{t['key']}.mp3")
      assert File.exist?(path), path.to_s
      assert_operator File.size(path), :<, 600_000
      assert t["licence"].present? && t["source"].present? && t.key?("attribution_required")
      assert_operator t["seconds"], :>=, 30
    end
  end

  test "text and captions up to 700 characters; longer is refused" do
    sign_in @author
    post statuses_path, params: { status: { kind: "text", body: "a" * 700, background: "mint", audience: "followers" } }
    assert_equal 700, @author.statuses.last.body.length
    assert_no_difference -> { Status.count } do
      post statuses_path, params: { status: { kind: "text", body: "a" * 701, background: "mint", audience: "followers" } }
    end
    assert_response :unprocessable_entity
    get new_status_path
    assert_select "textarea.st-preview-input[maxlength=700]"
    assert_select "textarea#status_caption[maxlength=700]"
  end
end
