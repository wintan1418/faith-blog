# frozen_string_literal: true

require "test_helper"

# The "birthdays today" card on the feed can be closed; it comes back the
# next day for the next birthdays.
class BirthdayCardTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("bday_me")
    @celebrant = create_member("bday_friend")
    ConnectionRequest.new(sender: @me, receiver: @celebrant, status: :accepted).save!(validate: false)
    today = Profile.today_for_birthdays
    @celebrant.profile.update!(birth_month: today.month, birth_day: today.day, birth_year: 1990)
    @key = "birthdays-#{today.iso8601}"
    sign_in @me
  end

  test "the card has a close button and stays closed for the day" do
    get feed_path
    assert_select "[data-testid=birthdays][data-controller=dismiss-card][data-dismiss-card-key-value=?]", @key
    assert_select "[data-testid=birthdays] .fc-birthdays-close[data-action='dismiss-card#close']"

    post dismissals_path, params: { key: @key }
    assert_response :no_content
    get feed_path
    assert_select "[data-testid=birthdays]", false
  end

  test "a card closed yesterday doesn't hide today's birthdays" do
    post dismissals_path, params: { key: "birthdays-#{(Profile.today_for_birthdays - 1).iso8601}" }
    get feed_path
    assert_select "[data-testid=birthdays]", text: /bday_friend/
  end
end
