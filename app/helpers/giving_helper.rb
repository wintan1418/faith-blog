# frozen_string_literal: true

module GivingHelper
  # Where a "Give to Brethreign" link goes. The apps get the www address: a
  # different host, so the app hands the giving page to the phone's browser
  # instead of taking the gift inside the app.
  def give_href = hotwire_native_app? ? "https://www.brethreign.com/donation" : donation_path
end
