# frozen_string_literal: true

# /picks/:id — one bot pick (a song, film, course or story) on its own page,
# so a shared link opens on Brethreign, for guests too, with a way to join.
class BotItemsController < ApplicationController
  def show
    @item = BotItem.live.includes(:bot_source).find(params[:id])
    @sharer = ShareReferral.capture(cookies: cookies, post: nil, ref: params[:ref], ip: request.remote_ip) unless user_signed_in?
    @more = BotItem.live.where(bot: @item.bot).where.not(id: @item.id).newest.limit(3)
  end
end
