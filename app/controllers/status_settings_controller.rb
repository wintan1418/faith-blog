# frozen_string_literal: true

# Status privacy: your Close friends list, who can reply, and who you've muted.
class StatusSettingsController < ApplicationController
  before_action :authenticate_user!

  PEOPLE_LIMIT = 200

  def show
    @close_ids = current_user.close_friendships.pluck(:friend_id).to_set
    @muted = User.where(id: current_user.status_mutes.select(:muted_id)).includes(profile: { avatar_attachment: :blob }).order(:username)
    ids = (current_user.connection_ids + current_user.active_follows.pluck(:following_id) + current_user.passive_follows.pluck(:follower_id) + @close_ids.to_a).uniq
    @query = params[:q].to_s.strip.first(40)
    people = User.active.where(id: ids).where.not(id: current_user.id).includes(profile: { avatar_attachment: :blob })
    people = people.where("users.username ILIKE ?", "%#{User.sanitize_sql_like(@query)}%") if @query.present?
    @people = people.to_a.sort_by { |u| [ @close_ids.include?(u.id) ? 0 : 1, u.username.downcase ] }.first(PEOPLE_LIMIT)
  end

  def update
    settings = %i[status_replies_allowed status_reshares_allowed].select { |key| params.key?(key) }
    current_user.update!(settings.index_with { |key| params[key] == "1" })
    redirect_to status_settings_path, notice: "Saved."
  end
end
