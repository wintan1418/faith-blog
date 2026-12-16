# frozen_string_literal: true

# One-tap Follow (and Follow all) on the "Find your people" card
# (feed/_people_to_follow, PeopleToFollow).
class PeopleToFollowController < ApplicationController
  before_action :authenticate_user!
  member_rate_limit to: 60, within: 10.minutes, only: %i[create all], name: "people-to-follow"

  ALL_AT_ONCE = 12

  def create
    person = User.active.find(params[:user_id])
    current_user.follow(person)
    BrethrenSuggestions.expire(current_user.id)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(person, :ptf_action),
                                                  partial: "feed/people_to_follow_done", locals: { person: person })
      end
      format.html { redirect_back fallback_location: feed_path }
    end
  end

  def all
    ids = Array(params[:user_ids]).first(ALL_AT_ONCE).map(&:to_i)
    User.active.where(id: ids).find_each { |person| current_user.follow(person) }
    BrethrenSuggestions.expire(current_user.id)
    following = current_user.active_follows.count
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.update("people-to-follow", partial: "feed/people_to_follow_all_done",
                                                                     locals: { count: following })
      end
      format.html { redirect_back fallback_location: feed_path }
    end
  end
end
