# frozen_string_literal: true

require "test_helper"

# Members' stories: written by members, approved by staff, scrolling on the homepage.
class TestimonialsTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("story_member", created_at: 10.days.ago)
    @admin = create_member("story_admin", role: :admin)
  end

  test "a member shares a story, and editing an approved one sends it back for review" do
    get testimonial_path
    assert_redirected_to new_user_session_path

    sign_in @member
    get testimonial_path
    assert_response :success
    assert_select "h1", text: "What has Brethreign meant to you?"

    patch testimonial_path, params: { testimonial: { body: "Too short" } }
    assert_response :unprocessable_entity

    patch testimonial_path, params: { testimonial: { body: "A calm, kind place where I can talk about work and faith.", byline: "Nurse · Houston" } }
    assert_redirected_to testimonial_path
    story = @member.reload.testimonial
    assert story.pending?
    assert_equal "Nurse · Houston", story.byline

    story.approve!
    patch testimonial_path, params: { testimonial: { body: "A calm, kind place where I can talk about work, family and faith." } }
    assert story.reload.pending?
    assert_equal 1, Testimonial.count
  end

  test "under-18 members can't share a story" do
    minor = create_member("story_minor")
    minor.profile.update_columns(birth_year: Date.current.year - 15)
    assert minor.profile.minor?
    sign_in minor
    get testimonial_path
    assert_redirected_to feed_path
  end

  test "only admins review stories, and approving, featuring and hiding work" do
    story = Testimonial.create!(user: @member, body: "A calm, kind place where I can talk about work and faith.")
    sign_in @member
    get admin_testimonials_path
    assert_response :redirect

    sign_in @admin
    get admin_testimonials_path
    assert_response :success
    assert_select "[data-testimonial=?]", story.id.to_s

    patch admin_testimonial_path(story, decision: "feature")
    assert story.reload.approved?
    assert story.featured?
    assert story.approved_at

    patch admin_testimonial_path(story, decision: "hide")
    assert story.reload.hidden?
    assert_not story.featured?
  end

  test "the homepage shows the stories only once at least three are approved" do
    stories = 3.times.map do |i|
      Testimonial.create!(user: create_member("story_wall#{i}"), body: "Story number #{i}: a calm, kind place online.", byline: "City #{i}")
    end
    stories.first(2).each(&:approve!)
    get root_path
    assert_select "#stories", false

    stories.last.approve!
    get root_path
    assert_select "#stories .lp-glass", 3
    assert_select "#stories blockquote", text: /Story number 0/
    assert_select "#stories h2", "In their own words"

    stories.first.user.update!(active: false)
    get root_path
    assert_select "#stories", false
  end

  test "the homepage cycles every story on three glass cards, long ones shortened but never rewritten" do
    long = "I found a church family here when I moved cities, and the Rooms gave me people to talk to about work and faith on the hard days. " \
           "Thank you for building something this kind."
    stories = 4.times.map do |i|
      Testimonial.create!(user: create_member("story_short#{i}"), body: i.zero? ? long : "Story number #{i}: a calm, kind place online.")
    end
    stories.each(&:approve!)
    stories.first.update_column(:featured, true)

    long = long * 2
    stories.first.update_column(:body, long)
    get root_path
    assert_select "#stories .lp-glass", 3
    assert_select "#stories template[data-landing-target=pool] [data-testimonial]", 4 # every story takes its turn
    quote = css_select("#stories [data-testid=story-quote]").first.text
    assert quote.end_with?("…"), quote
    assert_operator quote.length, :<=, 260
    assert long.start_with?(quote.delete_suffix("…")), "the shortened quote keeps the member's exact words"
    assert_equal long, stories.first.reload.body
    assert_select ".lp-marquee", false
  end

  test "settled-in members are asked once on the feed, and staff can preview it" do
    # One pop-up at a time: clear the ones that come first.
    @member.dismiss_card!(CelebrationsHelper::SHARE_NEWS_KEY)
    @member.dismiss_card!(CelebrationsHelper::FOLLOW_SOCIALS_KEY)
    @member.dismiss_card!("photo-nudge-#{Time.current.strftime('%Y-%m')}")
    Celebration.find_each { |c| @member.dismiss_card!(c.popup_key) }
    sign_in @member
    get feed_path
    assert_select "[data-testid=story-ask]"
    assert_select "[data-testid=story-ask-open][href=?]", testimonial_path

    @member.dismiss_card!(CelebrationsHelper::STORY_ASK_KEY)
    get feed_path
    assert_select "[data-testid=story-ask]", false

    newcomer = create_member("story_newcomer")
    sign_in newcomer
    get feed_path
    assert_select "[data-testid=story-ask]", false

    sign_in @admin
    get feed_path(preview: "story")
    assert_select "[data-testid=story-ask]"
  end
end
