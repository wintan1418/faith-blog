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
    assert_equal "We're starting a new position as Product Designer at Paystack", info.sentence(plural: true) # a Page speaks as "we"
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

  test "a finished pathway stage offers to celebrate it" do
    pathway = Pathways.all.first
    PathwayProgress.create!(user: @me, pathway: pathway.slug, stage: 1)
    sign_in @me

    get pathway_path(pathway.slug)
    assert_select "[data-testid=pathway-celebrate-1][href*=?]", "kind=course"
    assert_select "[data-testid=pathway-celebrate-2]", false
  end

  test "work anniversaries show in the first week of the month: your own to celebrate, connections' to congratulate" do
    ConnectionRequest.new(sender: @me, receiver: @friend, status: :accepted).save!(validate: false)
    @friend.experiences.create!(title: "Nurse", organization: "City Hospital", start_on: Date.new(2023, 12, 1), current: true)
    @me.experiences.create!(title: "Designer", organization: "Kuda", start_on: Date.new(2024, 12, 1), current: true)
    sign_in @me

    travel_to Time.zone.local(2026, 12, 3, 10) do
      get feed_path
      assert_select "[data-testid=work-anniversaries]", text: /3 years at City Hospital/
      assert_select "[data-testid=my-work-anniversary]", text: /You mark 2 years at Kuda/
      assert_select "[data-testid=my-work-anniversary] a[href*=?]", "kind=work_anniversary"
    end
    travel_to Time.zone.local(2026, 12, 20, 10) do
      get feed_path
      assert_select "[data-testid=work-anniversaries]", false
      assert_select "[data-testid=my-work-anniversary]", false
    end
  end

  test "closed work anniversary cards stay closed for the month" do
    ConnectionRequest.new(sender: @me, receiver: @friend, status: :accepted).save!(validate: false)
    @friend.experiences.create!(title: "Nurse", organization: "City Hospital", start_on: Date.new(2023, 12, 1), current: true)
    @me.experiences.create!(title: "Designer", organization: "Kuda", start_on: Date.new(2024, 12, 1), current: true)
    sign_in @me

    travel_to Time.zone.local(2026, 12, 3, 10) do
      get feed_path
      assert_select "[data-testid=work-anniversaries][data-dismiss-card-key-value=work-anniv-2026-12] .fc-birthdays-close"
      post dismissals_path, params: { key: "work-anniv-2026-12" }
      post dismissals_path, params: { key: "my-work-anniv-2026-12" }
      get feed_path
      assert_select "[data-testid=work-anniversaries]", false
      assert_select "[data-testid=my-work-anniversary]", false
    end
  end

  test "the link preview leads with what is being celebrated" do
    breath = @me.posts.create!(content: "<div>Hello</div>", status: :published, moderation_status: :approved,
                               milestone: Milestone.build(kind: "graduation", title: "BSc Nursing", org: "UNILAG"))
    card = PostOgCard.new(breath)
    assert_equal "I've graduated with BSc Nursing from UNILAG!", card.send(:title_text)
    assert_equal "Graduated", card.send(:label)
  end

  test "the What's new pop-up pictures Celebrate and links straight to the form" do
    Announcement.create!(kind: :release, title: "Celebrate your good news", published_at: Time.current,
                         body: "🎉 Celebrate your good news — Share it as a card. [[celebrate_card]]\n👏 One tap — Cheer others on. [[celebrate_cheers]]\n✍️ Where — Tap Breathe, then Celebrate. [[celebrate_how]]\n🙌 Try it now — Go on. [[celebrate]]")
    @me.update_columns(created_at: 2.days.ago)
    sign_in @me

    get feed_path
    assert_select "dialog.wn .wn-slide", 4
    assert_select "dialog.wn .wna", 3
    assert_select "dialog.wn [data-testid=wn-celebrate][href=?]", new_milestone_path
  end
end
