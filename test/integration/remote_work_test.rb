# frozen_string_literal: true

require "test_helper"

# Remote AI work guides: a dated board of which AI-training platforms are
# open, a step-by-step guide for each, and a flyer with a ready write-up.
# The worldwide edition is the main page; Nigeria is a country edition.
class RemoteWorkTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @edition = RemoteWork.edition
    @nigeria = RemoteWork.edition("nigeria")
  end

  test "every guide in every edition is complete, dated and linked to the platform's own page" do
    assert @edition.default?
    RemoteWork.editions.each_value do |edition|
      assert_kind_of Date, edition.checked_on
      assert_equal RemoteWork::STATUSES.sort, edition.labels.keys.sort
      assert_equal edition.guides.map(&:slug).uniq, edition.guides.map(&:slug)
      assert_empty edition.guides.map(&:slug) & RemoteWork.country_keys, "a guide must not be named like an edition"
      edition.guides.each do |guide|
        assert_includes RemoteWork::STATUSES, guide.status, guide.slug
        assert guide.steps.size >= 4, guide.slug
        assert guide.dos.any? && guide.donts.any? && guide.note.present? && guide.why.present?, guide.slug
        assert guide.official_url.start_with?("https://"), guide.slug
        guide.sources.each { |source| assert source.url.start_with?("https://"), "#{guide.slug}: #{source.url}" }
      end
      edition.others.each { |other| assert_includes RemoteWork::STATUSES, other.status, other.name }
    end
  end

  test "every guide has its flyer and its link picture" do
    RemoteWork.editions.each_value do |edition|
      ([ edition ] + edition.guides).each do |item|
        assert Rails.public_path.join(item.flyer_path.delete_prefix("/")).exist?, item.flyer_path
        assert Rails.public_path.join(item.preview_path.delete_prefix("/")).exist?, item.preview_path
      end
    end
  end

  test "anyone can read the board" do
    get remote_work_path
    assert_response :success
    assert_select "h1", text: @edition.headline
    assert_select "[data-testid=guide-micro1] .rw-status.is-open", text: "Open in most countries"
    assert_select "[data-testid=guide-check-your-country] .rw-status", text: "Check it yourself"
    assert_select "[data-testid=remote-work-editions] a[href='/remote-work/nigeria']", text: /Nigeria edition/
    assert_select ".rw-board li", @edition.others.size
    assert_select "[data-testid=remote-work-share] [data-testid=writeup]", text: /Never pay anyone/
    assert_select "meta[property='og:image'][content$='/share/remote-work/overview-landscape.jpg']"
  end

  test "a guide shows its steps, and shares the flyer with its write-up" do
    get remote_work_guide_path("mercor")
    assert_response :success
    assert_select ".rw-step", @edition.find("mercor").steps.size
    assert_select ".rw-glance dt", 4
    assert_select "[data-controller=flyer-share][data-flyer-share-image-value='/share/remote-work/mercor-portrait.png']"
    assert_select "[data-testid=writeup]", text: %r{1\. Find your country on Mercor's supported list.*remote-work/mercor\?ref=share}m
    assert_select "a[href^='https://wa.me/?text=']"
    assert_select "meta[property='og:image'][content$='/share/remote-work/mercor-landscape.jpg']"
  end

  test "the Nigeria edition has its own board, guides, flyers and links" do
    get "/remote-work/nigeria"
    assert_response :success
    assert_select "h1", text: @nigeria.headline
    assert_select "a[data-testid=guide-micro1][href='/remote-work/nigeria/micro1'] .rw-status", text: "Open to Nigeria"
    assert_select "[data-testid=remote-work-editions] a[href='/remote-work']", text: /Worldwide edition/
    assert_select "meta[property='og:image'][content$='/share/remote-work/nigeria/overview-landscape.jpg']"

    get "/remote-work/nigeria/nigerian-languages"
    assert_response :success
    assert_select "[data-controller=flyer-share][data-flyer-share-image-value='/share/remote-work/nigeria/nigerian-languages-portrait.png']"
    assert_select "[data-testid=writeup]", text: %r{remote-work/nigeria/nigerian-languages\?ref=share}
  end

  test "a closed platform warns instead of inviting" do
    get "/remote-work/nigeria/outlier"
    assert_response :success
    assert_select ".rw-hero.is-closed h1", text: /closed to Nigeria/
    assert_select "#rw-steps-title", text: "What to do instead"
    assert_select ".rw-glance", 0
  end

  test "an unknown guide is not found" do
    get remote_work_guide_path("nope")
    assert_response :not_found
    get "/remote-work/nigeria/nope"
    assert_response :not_found
  end

  test "a signed-out reader is invited to join and get the app; a member is not" do
    get remote_work_guide_path("micro1")
    assert_select "[data-testid=remote-work-join] a[href='#{new_user_registration_path(ref: "remote-work")}']"
    assert_select "[data-testid=app-prompt]"

    sign_in create_member("remote_reader", welcomed_at: Time.current, tour_completed_at: Time.current)
    get remote_work_guide_path("micro1")
    assert_response :success
    assert_select "[data-testid=remote-work-join]", 0
  end

  test "Tech Bro posts each guide once with its flyer, worldwide first, then waits for the next check" do
    create_member("page_boss", role: :super_admin)
    first = RemoteWorkPosts.post!
    assert_equal @edition.guides.first.hook, first.title
    assert first.images.attached?
    assert_includes first.content.to_s, "brethreign.com/remote-work/#{@edition.guides.first.slug}"
    assert_includes first.content.to_s, "Worldwide edition"
    assert_nil RemoteWorkPosts.post!, "one a day"

    all = RemoteWork.editions.values.flat_map(&:guides)
    (all.size - 1).times do |day|
      travel_to (day + 1).days.from_now do
        assert RemoteWorkPosts.post!
      end
    end
    assert_equal all.map(&:hook).sort, RemoteWorkPosts.posts.pluck(:title).sort
    assert_includes RemoteWorkPosts.posts.order(:created_at).last.content.to_s, "brethreign.com/remote-work/nigeria/"
    travel_to (all.size + 5).days.from_now do
      assert_nil RemoteWorkPosts.post!, "every guide has gone out"
    end
  end

  test "a guide's flyer is framed tall, so the feed and the post page show it whole" do
    create_member("page_boss", role: :super_admin)
    post = RemoteWorkPosts.post!
    post.images.first.blob.analyze
    get post_path(post)
    assert_response :success
    assert_select "figure.post-hero.is-tall"
  end

  test "the Career pathways page opens the door to it" do
    get pathways_path
    assert_select "a[data-testid=remote-work-door][href='#{remote_work_path}']"
  end
end
