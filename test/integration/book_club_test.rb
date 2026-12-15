# frozen_string_literal: true

require "test_helper"

# Brethreign Book Club: a chapter at a time, as parts of the book's series,
# posted by the Book Club page, with credit and a link to the book.
class BookClubTest < ActiveSupport::TestCase
  setup do
    @owner = create_member("bookclub_founder")
    @owner.update_columns(role: User.roles[:super_admin])
    official = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    official.memberships.create!(user: @owner, role: :owner, status: :active, accepted_at: Time.current)
  end

  test "Principles of Management: 18 complete chapter reviews" do
    book = BookClub.book("principles-of-management")
    assert_equal (1..18).to_a, book["chapters"].map { |c| c["chapter"] }
    book["chapters"].each do |c|
      %w[title hook big_idea in_practice faith_at_work].each { |k| assert c[k].present?, "chapter #{c['chapter']} #{k}" }
      assert_operator c["key_ideas"].size, :>=, 4
      assert_equal 3, c["questions"].size
      assert c.dig("framework", "name").present?
    end
  end

  test "Growing Up, Spiritually: 13 chapters, with its own headings and a link to get the book" do
    book = BookClub.book("growing-up-spiritually")
    assert_equal (1..13).to_a, book["chapters"].map { |c| c["chapter"] }
    post = BookClub.post_next!("growing-up-spiritually")
    assert_equal "Growing Up, Spiritually · Chapter 1: Locating Yourself", post.title
    text = post.content.to_plain_text
    assert_includes text, "Key scripture:"
    assert_includes text, "Living it out this week"
    assert_includes text, "A prayer"
    assert_not_includes text, "A tool worth knowing"
    assert_includes text, "we warmly encourage you to read it in full"
    assert_equal "Book Club: Growing Up, Spiritually", post.series.title
  end

  test "chapters go out in order, one at a time, as parts of the series" do
    first = BookClub.post_next!("principles-of-management")
    assert_equal "bookclub", first.page.handle
    assert_equal "Principles of Management · Chapter 1: Managing and Performing", first.title
    assert_equal 1, first.series_position
    assert_equal "Book Club: Principles of Management", first.series.title
    text = first.content.to_plain_text
    assert_includes text, "Welcome to the Brethreign Book Club", "the first chapter introduces the club"
    assert_includes text, "The big idea"
    assert_includes text, "Let's talk"
    assert_includes first.content.body.to_html, "openstax.org/details/books/principles-of-management"
    assert_includes text, "CC BY 4.0"

    assert_nil BookClub.post_next!("principles-of-management"), "one chapter a day"
    second = travel_to(1.day.from_now) { BookClub.post_next!("principles-of-management") }
    assert_equal 2, second.series_position
    assert_equal first.series, second.series
    assert_not_includes second.content.to_plain_text, "Welcome to the Brethreign Book Club"
  end

  test "the job posts the next chapter; an unknown book does nothing" do
    assert_difference -> { Post.count }, 1 do
      BotWriterJob.perform_now("book:principles-of-management")
    end
    assert_nil BookClub.post_next!("no-such-book")
  end
end
