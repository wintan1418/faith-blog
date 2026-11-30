# frozen_string_literal: true

# The Updates bots: each source's health, what was posted, and switches.
class Admin::BotsController < ApplicationController
  before_action :authenticate_user!
  before_action :authenticate_admin!
  layout "admin"

  def index
    @sources = BotSource.order(:bot, :topic, :name)
    @live_counts = BotItem.live.group(:bot_source_id).count
    @today = BotItem.where(status: %i[live hidden]).where(created_at: Time.current.beginning_of_day..).group(:bot).count
    @bot_filter = Bots::Catalog.find(params[:bot])&.key
    items = BotItem.where(status: %i[live hidden]).includes(:bot_source).newest
    items = items.where(bot: @bot_filter) if @bot_filter
    @items = items.limit(60)
    @screen_queue = BotItem.pending.where(bot: "screen").order(:created_at).limit(30)
  end

  # Brethreign Screen review: edit the words, then approve (goes live now) or skip.
  def review
    item = BotItem.pending.where(bot: "screen").find(params[:id])
    if params[:decision] == "skip"
      item.update!(status: :skipped, skip_reason: "skipped by #{current_user.username}")
      return redirect_to admin_bots_path(anchor: "screen-queue"), notice: "Skipped #{item.title}."
    end

    details = item.details.merge(
      "content_notes" => params[:content_notes].to_s.squish.presence,
      "discernment" => params[:discernment].to_s.squish.presence
    ).compact
    item.update!(summary: params[:summary].to_s.squish.truncate(400).presence || item.summary,
                 topic: params[:topic].presence_in(Bots::Catalog::SCREEN_TOPICS.keys) || item.topic,
                 details: details, status: :live, published_at: Time.current)
    redirect_to admin_bots_path(anchor: "screen-queue"), notice: "#{item.title} is live in Screen."
  end

  # Look a title up on TMDB by name and add it to the review queue.
  def add_screen
    item = Bots::ScreenScout.add(name: params[:name].to_s.strip, kind: params[:kind] == "tv" ? "tv" : "movie",
                                 topic: params[:topic], post: params[:summary].to_s, year: params[:year].presence&.to_i)
    redirect_to admin_bots_path(anchor: "screen-queue"), notice: item ? "Added #{item.title} for review." : "Couldn't add that title."
  rescue ArgumentError, Bots::Http::Error => e
    redirect_to admin_bots_path(anchor: "screen-queue"), alert: e.message
  end

  def refresh
    if params[:bot] == "screen"
      ScreenScoutJob.perform_later
      return redirect_to admin_bots_path(anchor: "screen-queue"), notice: "Looking for new picks. They'll appear below for review in a minute."
    end

    BotsRefreshJob.perform_later(params[:bot].presence_in(Bots::Catalog.keys), force: true)
    redirect_to admin_bots_path, notice: "Fetching now. New updates appear in a minute or two."
  end

  def toggle_source
    source = BotSource.find(params[:id])
    source.update!(active: !source.active)
    redirect_to admin_bots_path, notice: "#{source.name} #{source.active ? 'switched on' : 'switched off'}."
  end

  def toggle_item
    item = BotItem.where(status: %i[live hidden]).find(params[:id])
    item.update!(status: item.live? ? :hidden : :live)
    redirect_back fallback_location: admin_bots_path, notice: item.hidden? ? "Hidden from Updates." : "Shown in Updates again."
  end
end
