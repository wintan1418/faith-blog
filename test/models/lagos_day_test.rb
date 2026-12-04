require "test_helper"

# The shared "today" (verse of the day, golden breath) turns over at Lagos
# midnight, like the Daily Bible, not at midnight UTC.
class LagosDayTest < ActiveSupport::TestCase
  test "at 23:30 UTC it is already tomorrow in Lagos" do
    travel_to Time.utc(2026, 12, 4, 23, 30) do
      assert_equal Date.new(2026, 12, 5), LagosDay.today
    end
  end

  test "the verse of the day changes at Lagos midnight" do
    BibleVerse.update_all(active: false)
    3.times { |i| BibleVerse.create!(text: "Verse #{i}", reference: "John 1:#{i + 1}", active: true) }
    before = travel_to(Time.utc(2026, 12, 4, 22, 30)) { BibleVerse.of_the_day.id }
    after = travel_to(Time.utc(2026, 12, 4, 23, 30)) { BibleVerse.of_the_day.id }
    assert_not_equal before, after, "11:30pm Lagos vs 12:30am Lagos the next day"
  end
end
