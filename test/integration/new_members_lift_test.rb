# frozen_string_literal: true

require "test_helper"

# New and quiet members get seen: their posts are lifted and tagged, a "New
# brethren" strip sits a little way down the feed, and follow suggestions mix
# them in.
class NewMembersLiftTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    Rails.cache.clear
    @me = create_member("lift_viewer", welcomed_at: Time.current, tour_completed_at: Time.current)
    @me.update_column(:created_at, 3.months.ago)
    @old_hand = create_member("lift_old_hand")
    @old_hand.update_column(:created_at, 3.months.ago)
    @newbie = create_member("lift_newbie")
    @newbie.update_column(:created_at, 2.days.ago)
    @newbie.profile.avatar.attach(io: StringIO.new(Rails.root.join("public/icon.png").binread), filename: "a.png", content_type: "image/png")
  end

  test "a new member's post carries the New to Brethreign tag; an older member's does not" do
    first = breath_by(@newbie, "Hello everyone, just joined", at: 1.hour.ago)
    fresh = breath_by(@newbie, "Second one")
    settled = breath_by(@old_hand, "A settled thought")
    sign_in @me
    get feed_path
    assert_response :success
    assert_select "##{dom_id(fresh)} [data-testid=newcomer-tag]", text: "New to Brethreign"
    assert_select "##{dom_id(settled)} [data-testid=newcomer-tag]", 0
    assert_select "##{dom_id(first)} [data-testid=newcomer-tag]", 0, "a first breath already says so"
  end

  test "the snapshot marks a new member's own posts as newcomer, never anonymous, Page or the viewer's" do
    mine = breath_by(@me, "Mine")
    @me.update_column(:created_at, 1.day.ago)
    own = breath_by(@newbie, "Their own")
    anonymous = breath_by(@newbie, "Quietly").tap { |p| p.update_column(:anonymous, true) }
    settled = breath_by(@old_hand, "Older")

    entries = Feed::Snapshot.new(viewer: @me.reload, as_of: Time.current)
                            .mix(Post.published.where(id: [ mine, own, anonymous, settled ].map(&:id)).recent)
    flags = entries.to_h { |e| [ e[:id], e[:newcomer] ] }
    assert flags[own.id]
    assert_not flags[anonymous.id]
    assert_not flags[settled.id]
    assert_not flags[mine.id]
  end

  test "the New brethren strip shows a little way down page one, with Follow and Say welcome" do
    breath = breath_by(@newbie, "First day here")
    8.times { |i| breath_by(@old_hand, "Filler #{i}", at: (i + 1).minutes.ago) }
    3.times { |i| @me.follow(create_member("lift_followed_#{i}")) } # past "Find your people"
    sign_in @me
    get feed_path
    assert_response :success
    assert_select "[data-testid=people-to-follow]", 0
    assert_select "[data-testid=new-brethren]" do
      assert_select ".ptf-name", text: @newbie.display_name
      assert_select ".ptf-reason", text: "Joined 2 days ago"
      assert_select "form[action='#{people_to_follow_path(user_id: @newbie.id)}']"
      assert_select "a.nbr-welcome[href='#{post_path(breath, anchor: 'comment_form')}']"
    end

    post people_to_follow_path(user_id: @newbie.id), as: :turbo_stream
    assert @me.following?(@newbie)
    Rails.cache.clear
    get feed_path
    assert_select "[data-testid=new-brethren]", 0, "nobody left to show once they follow them"
  end

  test "the strip waits while Find your people shows, and stays closed for the week" do
    breath_by(@old_hand, "Something to read")
    sign_in @me
    get feed_path
    assert_select "[data-testid=people-to-follow]"
    assert_select "[data-testid=new-brethren]", 0

    3.times { |i| @me.follow(create_member("lift_follow_#{i}")) }
    @me.dismiss_card!(NewBrethren.dismiss_key)
    get feed_path
    assert_select "[data-testid=new-brethren]", 0
  end

  private

  def breath_by(user, text, at: Time.current)
    Post.create!(user: user, kind: :breath, status: :published, content: "<div>#{text}</div>", published_at: at, created_at: at)
  end
end
