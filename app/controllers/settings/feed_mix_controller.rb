# frozen_string_literal: true

# "Make your feed yours": which categories a member's main feed shows.
# Everything (the default), just people, or their own mix.
class Settings::FeedMixController < ApplicationController
  before_action :authenticate_user!

  def update
    picked = case params[:mode]
    when "people" then [ "people" ]
    when "mix"    then FeedCategories.normalize(params[:categories])
    else []
    end
    stored = params[:rooms] == "1" ? picked + [ User::ROOMS_IN_FEED ] : picked
    current_user.update!(feed_categories: stored)
    redirect_to feed_path, status: :see_other, notice: notice_for(picked)
  end

  private

  def notice_for(picked)
    return "Your feed shows everything." if picked.empty?
    return "Your feed shows just people." if picked == [ "people" ]

    "Your feed is set: #{picked.map { |key| FeedCategories.find(key).name }.to_sentence}."
  end
end
