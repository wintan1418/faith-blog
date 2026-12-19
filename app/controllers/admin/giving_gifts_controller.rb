# frozen_string_literal: true

# Admin → Giving: gifts reported from /give ("I've sent it") waiting to be
# confirmed, the confirmed ledger behind the page's public progress, and a
# form to record a gift that arrived another way.
class Admin::GivingGiftsController < ApplicationController
  before_action :authenticate_admin!
  layout "admin"

  def index
    @progress = GivingGift.progress
    @reported = GivingGift.reported.order(created_at: :desc)
    @confirmed = GivingGift.confirmed.order(received_on: :desc, confirmed_at: :desc).limit(100)
    @declined = GivingGift.where(status: "declined").order(updated_at: :desc).limit(20)
    @gift = GivingGift.new(via: "venmo", currency: "USD", received_on: Date.current)
  end

  # Record a gift that has already landed: confirmed straight away.
  def create
    gift = GivingGift.new(record_params.except(:usd).merge(status: "reported", phase: GivingGift.current_phase))
    GivingGift.transaction do
      gift.save!
      gift.confirm!(by: current_user, usd: record_params[:usd], received_on: record_params[:received_on])
    end
    thank(gift) if params[:send_thanks] == "1"
    redirect_to admin_giving_gifts_path, notice: "Recorded #{gift.display_amount}. The page now shows $#{GivingGift.progress.raised_usd} raised."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to admin_giving_gifts_path, alert: e.record.errors.full_messages.to_sentence
  end

  def update
    gift = GivingGift.find(params[:id])
    case params[:decision]
    when "confirm"
      gift.confirm!(by: current_user, usd: params[:usd], received_on: params[:received_on])
      thank(gift) if params[:send_thanks] == "1"
      notice = "Confirmed #{gift.display_amount}#{' and sent the thank-you' if params[:send_thanks] == '1' && gift.email.present?}."
    when "decline"
      gift.update!(status: "declined")
      notice = "Marked as not received."
    else
      return head(:unprocessable_entity)
    end
    redirect_to admin_giving_gifts_path, notice: notice
  rescue ActiveRecord::RecordInvalid => e
    redirect_to admin_giving_gifts_path, alert: e.record.errors.full_messages.to_sentence
  end

  private

  def thank(gift)
    GivingMailer.thank_you(gift).deliver_later if gift.email.present?
  end

  def record_params
    params.expect(giving_gift: [ :amount, :currency, :usd, :via, :name, :email, :message, :show_name, :received_on ])
  end
end
