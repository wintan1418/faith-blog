# frozen_string_literal: true

require "test_helper"

# "Celebrate": a milestone shared to the feed as a card others congratulate in one tap.
class MilestonesTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("milestone_me")
    @friend = create_member("milestone_friend")
  end

  test "the data is built on the server: unknown kinds and missing answers are refused, strings are clipped" do
    assert_nil Milestone.build(kind: "lottery", title: "x")
    assert_nil Milestone.build(kind: "new_position", title: "  ")
    assert_nil Milestone.build(kind: "work_anniversary", years: "0")

    data = Milestone.build(kind: "new_position", title: "  Product   Designer ", org: "Paystack", years: 9, thanks: true)
    assert_equal({ "v" => 1, "kind" => "new_position", "title" => "Product Designer", "org" => "Paystack", "thanks" => true }, data)
    assert_operator Milestone.build(kind: "course", title: "a" * 500)["title"].length, :<=, Milestone::TITLE_MAX

    info = Milestone.new(Milestone.kind("new_position"), data)
    assert_equal "I'm starting a new position as Product Designer at Paystack", info.sentence
    assert_equal "I'm happy to share that I'm starting a new position as Product Designer at Paystack!", info.announcement
    assert_equal "is starting a new position as Product Designer at Paystack", info.about
    assert_equal "I'm celebrating 3 years at Acme", Milestone.new(Milestone.kind("work_anniversary"), Milestone.build(kind: "work_anniversary", years: 3, org: "Acme")).sentence
  end

  test "the form offers every occasion and arrives filled in from a profile entry" do
    experience = @me.experiences.create!(title: "Backend Engineer", organization: "Flutterwave", start_on: Date.current)
    sign_in @me

    get new_milestone_path(kind: "new_position", experience: experience.id)
    assert_response :success
    assert_select "input[type=radio][name=kind]", Milestone::KINDS.size
    assert_select "input[name=kind][value=new_position][checked]"
    assert_select "input[name=title][value=?]", "Backend Engineer"
    assert_select "input[name=org][value=?]", "Flutterwave"
  end

  test "sharing makes a breath with the card, and others can congratulate in one tap" do
    sign_in @me
    assert_difference -> { @me.posts.count }, 1 do
      post milestones_path, params: { kind: "certification", title: "AWS Cloud Practitioner", org: "Amazon", thanks: "1", note: "Six months of evenings." }
    end
    breath = @me.posts.order(:id).last
    assert_redirected_to post_path(breath)
    assert breath.milestone?
    assert breath.published?

    # The author sees the card without the one-tap replies.
    get post_path(breath)
    assert_select "[data-testid=milestone-card]", text: /I've earned a new certification: AWS Cloud Practitioner from Amazon!/
    assert_select "[data-testid=milestone-card]", text: /Six months of evenings/
    assert_select "[data-testid=milestone-card] .mile-thanks", text: Milestone::THANKS
    assert_select "[data-testid=milestone-cheers]", false

    sign_out @me
    sign_in @friend
    get post_path(breath)
    assert_select "[data-testid=milestone-cheers] form", Milestone::CHEERS.size

    assert_difference -> { breath.comments.count }, 1 do
      post post_comments_path(breath), params: { comment: { content: Milestone::CHEERS.first } }
    end
    # Once you've congratulated, the buttons go.
    get post_path(breath)
    assert_select "[data-testid=milestone-cheers]", false
  end

  test "nothing is shared when the answer is missing, and guests are sent to sign in" do
    post milestones_path, params: { kind: "new_position", title: "x" }
    assert_redirected_to new_user_session_path

    sign_in @me
    assert_no_difference -> { Post.count } do
      post milestones_path, params: { kind: "new_position", title: "" }
    end
    assert_redirected_to new_milestone_path(kind: "new_position")
  end

  test "adding a role to the profile offers to celebrate it, and the feed has a Celebrate chip" do
    sign_in @me
    post settings_experiences_path, params: { experience: { title: "Data Analyst", organization: "Kuda", start_month: Date.current.strftime("%Y-%m"), current: "1" } }
    experience = @me.experiences.order(:id).last
    assert_redirected_to edit_settings_professional_path(celebrate: "experience-#{experience.id}")
    follow_redirect!
    assert_select "[data-testid=milestone-nudge] a[href=?]", new_milestone_path(kind: "new_position", experience: experience.id)

    get feed_path
    assert_select "[data-testid=celebrate-chip][href=?]", new_milestone_path
  end

  test "followers are told what is being celebrated" do
    breath = @me.posts.create!(content: "<div>Hello</div>", status: :published, moderation_status: :approved,
                               milestone: Milestone.build(kind: "promotion", title: "Team Lead", org: "Kuda"))
    note = Notification.new(user: @friend, actor: @me, notifiable: breath, notification_type: :breath_from_followee)
    assert_match(/has been promoted to Team Lead at Kuda\. Say congratulations/, note.message)
  end
end
