# frozen_string_literal: true

require "test_helper"

class CalmDigestTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @me   = create_member("cdme")
    @ada  = create_member("cdada")
    @tim  = create_member("cdtim")
    @sam  = create_member("cdsam")
    @me.active_follows.create!(following: @ada)
  end

  def breath(user, text, at: 2.hours.ago, **attrs)
    Post.create!(user: user, content: text, status: :published, moderation_status: :approved, published_at: at, **attrs)
  end

  def love(post, *users) = users.each { |u| Like.create!(user: u, likeable: post) }

  test "what people you follow loved comes first, most loved first" do
    once  = breath(@tim, "Loved once")
    twice = breath(@sam, "Loved twice")
    love(once, @ada)
    love(twice, @ada)
    @me.active_follows.create!(following: @tim)
    love(twice, @tim)

    digest = CalmDigest.for(@me)
    assert_equal [ twice, once ], digest.network.first(2)
  end

  test "when the network comes up short, today's most loved fill in as suggested" do
    network = breath(@tim, "Ada loved this")
    love(network, @ada)
    popular = breath(@sam, "Everyone loved this")
    love(popular, @tim, @sam)

    digest = CalmDigest.for(@me)
    assert_equal [ network ], digest.network
    assert_includes digest.suggested, popular
    assert_not_includes digest.suggested, network
  end

  test "leaves out your own, anonymous, excluded and blocked authors' breaths" do
    mine      = breath(@me, "My own")
    anonymous = breath(@tim, "Secret", anonymous: true)
    on_screen = breath(@tim, "Already read")
    blocked   = breath(@sam, "From someone I blocked")
    [ mine, anonymous, on_screen, blocked ].each { |p| love(p, @ada) }
    MessageBlock.create!(blocker: @me, blocked: @sam)

    digest = CalmDigest.for(@me, exclude_ids: [ on_screen.id ])
    all = digest.network + digest.suggested
    [ mine, anonymous, on_screen, blocked ].each { |p| assert_not_includes all, p }
  end

  test "is empty when nothing was loved today" do
    breath(@tim, "Quiet day")
    assert CalmDigest.for(@me).empty?
  end
end
