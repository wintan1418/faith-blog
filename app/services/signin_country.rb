# frozen_string_literal: true

# Where a member usually signs in from: the most common country in their last
# 20 visits. Saved on the profile so members who haven't set a country still
# show up under it in People by country (their flag still waits for them to
# confirm it).
#
#   SigninCountry.guess(user)     # => "US" or nil
#   SigninCountry.refresh!(user)  # saves the guess on the profile
#   SigninCountry.backfill!       # => number of profiles updated
module SigninCountry
  RECENT_VISITS = 20

  module_function

  def guess(user)
    codes = Ahoy::Visit.where(user_id: user.id).where.not(country: [ nil, "" ])
                       .order(started_at: :desc).limit(RECENT_VISITS).pluck(:country)
    normalize(codes.tally.max_by(&:last)&.first)
  end

  def normalize(code)
    code = CountryNames.all.key(code) || code if code.to_s.length > 2 # stored as a name
    code = code.to_s.upcase
    code if CountryNames.valid?(code)
  end

  def refresh!(user, code = guess(user))
    profile = user.profile or return false
    return false if code.nil? || profile.signin_country == code

    profile.update_column(:signin_country, code)
  end

  def backfill!
    User.active.includes(:profile).find_each.count { |user| refresh!(user) }
  end
end
