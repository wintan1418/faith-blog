# frozen_string_literal: true

require "test_helper"

# "What's new" slides with a recording of the real feature: the clip plays in
# a phone frame (lazy, muted, looping, with a poster); slides without one
# look as before; admins upload the clips with the release.
class WhatsNewDemosTest < ActionDispatch::IntegrationTest
  PHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"

  setup do
    @member = create_member("wnd_member")
    @member.update_columns(created_at: 1.week.ago)
    Announcement.releases.delete_all
  end

  def release_with_demo(body)
    Announcement.create!(kind: :release, title: "Read together", body: body).tap do |release|
      release.demos.attach(io: file_fixture("demo.mp4").open, filename: "fellowship.mp4", content_type: "video/mp4")
      release.demo_posters.attach(io: file_fixture("status-photo.jpg").open, filename: "fellowship.jpg", content_type: "image/jpeg")
    end
  end

  test "a demo slide plays the recording with its poster and keeps its button" do
    release_with_demo(<<~BODY)
      📖 Fellowship - Read a passage with someone [[fellowship]] [[demo]]
      🎂 Birthdays - Celebrate your brethren
    BODY
    sign_in @member
    get feed_path

    assert_select "dialog.wn.has-demos"
    assert_select "dialog.wn .wn-slide.is-demo", count: 1
    assert_select "dialog.wn .wn-slide.is-demo video.wn-demo-media[src][poster][muted][loop][playsinline][preload=none]", count: 1
    assert_select "dialog.wn .wn-slide.is-demo video:not([autoplay])"
    assert_select "dialog.wn .wn-slide.is-demo .wn-demo-toggle"
    assert_select "dialog.wn .wn-slide.is-demo a[data-testid=wn-fellowship][href=?]", fellowship_path
    # The slide without a demo keeps its icon.
    assert_select "dialog.wn .wn-slide:not(.is-demo) .wn-emoji-wrap", count: 1
  end

  test "a release without demos looks as before" do
    Announcement.create!(kind: :release, title: "New", body: "🎂 Birthdays - Celebrate your brethren\n🌅 21 Days - One small thing [[together]]")
    sign_in @member
    get feed_path

    assert_select "dialog.wn"
    assert_select "dialog.wn.has-demos", count: 0
    assert_select "dialog.wn video", count: 0
    assert_select "dialog.wn .wn-emoji-wrap", count: 2
    assert_select "dialog.wn a[data-testid=wn-together][href=?]", together_path
  end

  test "the live duels slide has a Play live button to the games page" do
    release_with_demo("🎮 Live duels - Play a friend live [[duels]] [[demo]]")
    sign_in @member
    get feed_path

    assert_select "dialog.wn .wn-slide.is-demo video.wn-demo-media[src]"
    assert_select "dialog.wn a[data-testid=wn-duels][href=?]", games_path, text: "Play live"
  end

  test "a slide asking for a demo that isn't attached falls back to its icon" do
    Announcement.create!(kind: :release, title: "New", body: "📖 Fellowship - Read together [[demo]]")
    sign_in @member
    get feed_path

    assert_select "dialog.wn video", count: 0
    assert_select "dialog.wn .wn-emoji-wrap", count: 1
  end

  test "a [[computers]] slide is skipped on phones" do
    release_with_demo("📖 Fellowship - Read together [[demo]]\n👀 Hover card - Rest on a name [[computers]]")
    sign_in @member

    get feed_path
    assert_select "dialog.wn .wn-slide", count: 2

    get feed_path, headers: { "User-Agent" => PHONE }
    assert_select "dialog.wn .wn-slide", count: 1
    assert_select "dialog.wn .wn-title", text: "Fellowship"
  end

  test "an admin publishes a release with demo videos and posters" do
    admin = create_member("wnd_admin", role: :admin)
    sign_in admin

    get new_admin_announcement_path
    assert_select "input[type=file][name=?][multiple]", "announcement[demos][]"
    assert_select "input[type=file][name=?][multiple]", "announcement[demo_posters][]"

    assert_difference -> { Announcement.count } do
      post admin_announcements_path, params: { announcement: {
        kind: "release", title: "Read together", kicker: "What's new",
        body: "📖 Fellowship - Read a passage with someone [[fellowship]] [[demo]]",
        demos: [ fixture_file_upload("demo.mp4", "video/mp4") ],
        demo_posters: [ fixture_file_upload("status-photo.jpg", "image/jpeg") ]
      } }
    end
    release = Announcement.order(:id).last
    assert_equal 1, release.demos.count
    assert_equal 1, release.demo_posters.count
    assert release.demo_for(release.slides.first).video?

    follow_redirect!
    assert_select "[data-testid=announcement-demos] li", text: /Slide 1 "Fellowship": demo\.mp4, poster status-photo\.jpg/
  end

  test "a text file is refused as a demo" do
    sign_in create_member("wnd_admin2", role: :admin)

    assert_no_difference -> { Announcement.count } do
      post admin_announcements_path, params: { announcement: {
        kind: "release", title: "Oops", body: "A - b [[demo]]",
        demos: [ Rack::Test::UploadedFile.new(StringIO.new("hi"), "text/plain", original_filename: "notes.txt") ]
      } }
    end
    assert_response :unprocessable_entity
  end
end
