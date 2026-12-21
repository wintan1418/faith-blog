# frozen_string_literal: true

require "test_helper"

# Admin → Toons studio: the Toons person writes an episode and it goes out as
# BrethreignToons, in the Toons room, as the next part of its series.
class ToonsStudioTest < ActionDispatch::IntegrationTest
  setup do
    @toons = create_member(ToonEpisode::ACCOUNT)
    @room = Room.find_by(slug: "toons") || Room.create!(name: "Toons", slug: "toons", description: "Brethreign Toons")
    @series = Series.create!(user: @toons, title: "Jane & James")
    @artist = create_member("ts_artist")
    @artist.update!(staff: true, staff_areas: [ "toons" ])
  end

  def strip = fixture_file_upload("status-photo.jpg", "image/jpeg")

  def episode(**attrs)
    { series_id: @series.id, episode: 1, title: "The Group Chat", intro: "James is laughing on the sofa.",
      question: "Who gets the best of your laughter?", references: "Proverbs 5:18", strip: strip }.merge(attrs)
  end

  test "schedule an episode: posted as BrethreignToons, in the Toons room, in its series" do
    sign_in @artist
    get new_admin_toon_path
    assert_response :success
    assert_select "option", text: "Jane & James"

    slot = 2.days.from_now.in_time_zone("Africa/Lagos").change(hour: 18)
    assert_difference -> { Post.count } do
      post admin_toons_path, params: { toon_episode: episode(publish_at: slot.strftime("%Y-%m-%dT%H:%M")) }
    end
    assert_redirected_to admin_toons_path
    post = Post.last
    assert_equal @toons, post.user
    assert_equal @room, post.room
    assert_equal @series, post.series
    assert_equal 1, post.series_position
    assert_equal "Jane & James · Episode 1: The Group Chat", post.title
    assert post.scheduled?
    assert_equal slot, post.scheduled_for
    assert post.long_form?
    assert_equal 1, post.images.count
    html = post.content.body.to_html
    assert_includes html, "<strong>Who gets the best of your laughter?</strong>"
    assert_includes html, "📖 Proverbs 5:18"
    assert_includes html, "returns next #{slot.strftime('%A')}"
    assert_includes html, "brethreign.com/series/"
    assert ModerationLog.exists?(moderator: @artist, action: "toon_scheduled")

    follow_redirect!
    assert_select "[data-testid=toon-upcoming]", text: /Episode 1: The Group Chat/
  end

  test "no time publishes now; the episode number can't be used twice" do
    sign_in @artist
    post admin_toons_path, params: { toon_episode: episode(publish_at: "") }
    assert Post.last.published?

    assert_no_difference -> { Post.count } do
      post admin_toons_path, params: { toon_episode: episode(title: "Again", publish_at: "") }
    end
    assert_response :unprocessable_entity
    assert_select "[data-testid=toon-errors]", text: /Episode 1 of Jane & James already exists/
  end

  test "the strip is required, and words are escaped" do
    sign_in @artist
    post admin_toons_path, params: { toon_episode: episode(strip: nil) }
    assert_response :unprocessable_entity
    assert_select "[data-testid=toon-errors]", text: /comic strip/

    post admin_toons_path, params: { toon_episode: episode(intro: "<script>x</script>", publish_at: "") }
    assert_not_includes Post.last.content.body.to_html, "<script>"
  end

  test "cancel a scheduled episode" do
    sign_in @artist
    post admin_toons_path, params: { toon_episode: episode(publish_at: 3.days.from_now.strftime("%Y-%m-%dT%H:%M")) }
    scheduled = Post.last
    assert scheduled.scheduled?, flash[:alert].to_s
    assert_difference -> { Post.count }, -1 do
      delete admin_toon_path(scheduled.id)
    end
  end

  test "only admins and the Toons person get in" do
    sign_in create_member("ts_member")
    get admin_toons_path
    assert_redirected_to root_path

    social = create_member("ts_social")
    social.update!(staff: true, staff_areas: [ "social" ])
    sign_in social
    get admin_toons_path
    assert_redirected_to root_path
  end
end
