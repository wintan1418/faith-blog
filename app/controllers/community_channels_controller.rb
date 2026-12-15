# frozen_string_literal: true

# Channels: owners and admins add, set up and remove them; any member can
# mute one for themself.
class CommunityChannelsController < ApplicationController
  include CommunityScope

  before_action :authenticate_user!
  before_action :set_community_and_require_membership!
  before_action :require_leader!, except: :mute
  before_action :set_channel, only: %i[update destroy mute]

  def create
    channel = @community.channels.build(name: nested_param(:community_channel, :name).to_s.strip, position: @community.channels.count,
                                        posting: posting_param || "everyone", private: private_param || false)
    if channel.save
      redirect_to community_path(@community, channel: channel.slug), notice: "Channel added."
    else
      redirect_to community_path(@community), alert: channel.errors.full_messages.to_sentence
    end
  end

  # Who may post, who may see it, and (for a private channel) who is in it.
  def update
    @channel.posting = posting_param if posting_param
    @channel.private = private_param unless private_param.nil?
    if @channel.save
      @channel.set_people!(nested_param(:community_channel, :people)) if @channel.private? && params.dig(:community_channel, :people_sent)
      redirect_to community_path(@community, channel: @channel.slug), notice: "Channel updated."
    else
      redirect_to community_path(@community, channel: @channel.slug), alert: @channel.errors.full_messages.to_sentence
    end
  end

  # Posts in a removed channel stay, in General. A private channel's posts
  # go with it, so nothing private spills into the open.
  def destroy
    was_private = @channel.private?
    @channel.remove!
    redirect_to community_path(@community), notice: (was_private ? "Private channel and its posts removed." : "Channel removed. Its posts are now in General.")
  end

  # Stop (or start again) being alerted about new posts in this channel.
  def mute
    ids = @membership.muted_channel_ids
    @membership.update!(muted_channel_ids: ids.include?(@channel.id) ? ids - [ @channel.id ] : ids + [ @channel.id ])
    redirect_to community_path(@community, channel: @channel.slug),
                notice: (@membership.channel_muted?(@channel) ? "Muted ##{@channel.name}. You will still hear when you are mentioned." : "Alerts for ##{@channel.name} are back on.")
  end

  private

  def set_channel
    @channel = @community.visible_channels(current_user).find_by!(slug: params[:id])
  end

  def posting_param = nested_param(:community_channel, :posting).to_s.presence_in(CommunityChannel.postings.keys)

  def private_param
    value = nested_param(:community_channel, :private)
    value.nil? ? nil : ActiveModel::Type::Boolean.new.cast(value)
  end
end
