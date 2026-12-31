# frozen_string_literal: true

require "test_helper"

# Room champions (hosts pick up to three members a month, who get a badge)
# and "Suggest a Room" (members propose, others vote, staff open the Room).
class RoomChampionsAndIdeasTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @room = Room.create!(name: "Career Talk", description: "Work and calling", room_type: :general, is_public: true)
    @host = create_member("rc_host")
    @helper = create_member("rc_helper")
    @member = create_member("rc_member")
    @outsider = create_member("rc_outsider")
    @room.room_memberships.create!(user: @host, role: :moderator)
    @room.room_memberships.create!(user: @helper)
    @room.room_memberships.create!(user: @member)
  end

  # ── Champions ──────────────────────────────────────────────────────
  test "a host chooses a champion, who is told and gets the badge" do
    sign_in @host
    assert_difference -> { RoomChampion.count } => 1, -> { @helper.notifications.room_champion.count } => 1 do
      post room_champions_path(@room), params: { user_id: @helper.id, note: "Answers every question" }
    end
    assert_redirected_to room_path(@room)

    champion = RoomChampion.last
    assert_equal RoomChampion.this_month, champion.month
    assert_equal "Answers every question", champion.note
    assert_match "You're a champion in Career Talk this month", @helper.notifications.last.message

    get room_path(@room)
    assert_select ".rmc-person .rmc-name", text: /rc_helper/
    assert_select ".rmc-flair", text: "★ Champion"

    get user_path(@helper.username, tab: "about") # milestones live on About
    assert_select ".rmc-badge", text: /Champion · Career Talk/
  end

  test "a host can choose by username" do
    sign_in @host
    post room_champions_path(@room), params: { username: "@rc_helper" }
    assert_equal [ @helper ], @room.current_champions.map(&:user)
  end

  test "members who aren't hosts can't choose champions" do
    sign_in @member
    assert_no_difference -> { RoomChampion.count } do
      post room_champions_path(@room), params: { user_id: @helper.id }
    end
    assert_equal "Only this Room's hosts can choose champions.", flash[:alert]
  end

  test "staff can choose in any Room" do
    staff = create_member("rc_staff", role: :admin)
    sign_in staff
    assert_difference -> { RoomChampion.count } => 1 do
      post room_champions_path(@room), params: { user_id: @helper.id }
    end
  end

  test "champions must be members, and a Room has three a month at most" do
    sign_in @host
    post room_champions_path(@room), params: { user_id: @outsider.id }
    assert_equal "Pick someone who is a member of this Room.", flash[:alert]

    extra = Array.new(3) { |i| create_member("rc_extra_#{i}").tap { |u| @room.room_memberships.create!(user: u) } }
    extra.each { |u| post room_champions_path(@room), params: { user_id: u.id } }
    assert_equal 3, @room.room_champions.current.count
    post room_champions_path(@room), params: { user_id: @helper.id }
    assert_equal "A Room can have 3 champions a month", flash[:alert]
  end

  test "last month's champions don't show this month" do
    RoomChampion.create!(room: @room, user: @helper, chosen_by: @host, month: 1.month.ago.to_date.beginning_of_month)
    assert_empty @room.current_champions
    get room_path(@room)
    assert_select ".rmc", count: 0
  end

  test "a host removes a champion" do
    champion = RoomChampion.create!(room: @room, user: @helper, chosen_by: @host)
    sign_in @host
    delete room_champion_path(@room, champion)
    assert_not RoomChampion.exists?(champion.id)
  end

  test "hosts see the most active members as suggestions" do
    post_record = Post.create!(user: @member, room: @room, title: "Changing careers at 40", content: "Has anyone done it?",
                               status: :published, moderation_status: :approved, published_at: 1.day.ago)
    2.times { |i| Comment.create!(post: post_record, user: @helper, content: "Reply #{i}") }
    assert_equal [ @helper, @member ], @room.helpful_members.first(2)

    sign_in @host
    get room_path(@room)
    assert_select ".rmc-suggest-btn", text: /rc_helper/
  end

  test "the badge shows on a champion's breath in the Room" do
    RoomChampion.create!(room: @room, user: @helper, chosen_by: @host)
    Post.create!(user: @helper, room: @room, title: "Interview tips that worked", content: "Three things",
                 status: :published, moderation_status: :approved, published_at: 1.hour.ago)
    get room_path(@room)
    assert_select ".fc-breath-head-author .rmc-flair", text: "★ Champion"
  end

  # ── Room ideas ─────────────────────────────────────────────────────
  test "a member suggests a Room and it starts with their vote" do
    sign_in @member
    assert_difference -> { RoomIdea.count } => 1 do
      post room_ideas_path, params: { room_idea: { name: "#Remote jobs", description: "Work from anywhere" } }
    end
    idea = RoomIdea.last
    assert_equal "Remote jobs", idea.name
    assert_equal 1, idea.votes_count
    assert idea.voted_by?(@member)

    get rooms_path
    assert_select "#room-ideas .rmi-idea-name", text: "Remote jobs"
    assert_select "#room-ideas .rmi-vote.is-voted"
  end

  test "an idea can't repeat a Room or another idea" do
    sign_in @member
    post room_ideas_path, params: { room_idea: { name: "career talk" } }
    assert_match "already a Room or an idea", flash[:alert]
  end

  test "a member has three ideas waiting at most" do
    sign_in @member
    %w[One Two Three Four].each { |n| post room_ideas_path, params: { room_idea: { name: "Idea #{n}" } } }
    assert_equal 3, RoomIdea.open.where(user: @member).count
  end

  test "members vote an idea up once, and can take the vote back" do
    idea = RoomIdea.create!(user: @member, name: "Parents who code")
    sign_in @helper
    post vote_room_idea_path(idea)
    post vote_room_idea_path(idea)
    assert_equal 1, idea.reload.votes_count

    delete vote_room_idea_path(idea), as: :turbo_stream
    assert_equal 0, idea.reload.votes_count
    assert_match "turbo-stream", response.body
  end

  test "the most voted ideas come first" do
    quiet = RoomIdea.create!(user: @member, name: "Quiet idea")
    loved = RoomIdea.create!(user: @member, name: "Loved idea")
    [ @helper, @host ].each { |u| loved.votes.create!(user: u) }
    quiet.votes.create!(user: @helper)
    assert_equal [ loved, quiet ], RoomIdea.open.ranked.to_a
  end

  test "staff open an idea: the Room is created, its suggester joins and is told" do
    idea = RoomIdea.create!(user: @member, name: "Remote jobs", description: "Work from anywhere")
    staff = create_member("rc_staff2", role: :admin)
    sign_in staff
    assert_difference -> { Room.count } => 1, -> { @member.notifications.room_idea_opened.count } => 1 do
      post open_room_idea_path(idea)
    end
    room = Room.find_by!(name: "Remote jobs")
    assert_redirected_to room_path(room)
    assert idea.reload.opened?
    assert_equal room, idea.room
    assert room.room_memberships.exists?(user: @member)
    assert_equal room_path(room), @member.notifications.last.target_path
  end

  test "members can't open or set aside ideas" do
    idea = RoomIdea.create!(user: @member, name: "Remote jobs")
    sign_in @helper
    assert_no_difference -> { Room.count } do
      post open_room_idea_path(idea)
    end
    post decline_room_idea_path(idea)
    assert idea.reload.open?
  end

  test "a set-aside idea leaves the list" do
    idea = RoomIdea.create!(user: @member, name: "Remote jobs")
    sign_in create_member("rc_staff3", role: :moderator)
    post decline_room_idea_path(idea)
    assert idea.reload.declined?
    get rooms_path
    assert_select ".rmi-idea-name", text: "Remote jobs", count: 0
  end

  test "guests see the ideas with a way to sign in" do
    RoomIdea.create!(user: @member, name: "Remote jobs")
    get rooms_path
    assert_select "#room-ideas .rmi-idea-name", text: "Remote jobs"
    assert_select "#room-ideas a.rmi-new-btn", text: "Sign in to suggest a Room"
  end

  test "deleting an account keeps the champions and Rooms its host picked" do
    champion = RoomChampion.create!(room: @room, user: @helper, chosen_by: @host)
    @host.destroy
    assert_nil champion.reload.chosen_by_id
  end
end
