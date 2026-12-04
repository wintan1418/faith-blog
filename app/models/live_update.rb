# frozen_string_literal: true

# One short post on a Live Moment's wall. It shows at once (and to everyone
# watching, live); the AI reads it right after, and anything on the narrow
# remove list comes straight back off the wall.
class LiveUpdate < ApplicationRecord
  KINDS = %w[update prayer].freeze
  MAX = 280

  belongs_to :live_event
  belongs_to :user

  normalizes :body, with: ->(b) { b.to_s.strip.gsub(/\n{3,}/, "\n\n") }
  validates :body, presence: true, length: { maximum: MAX }
  validates :kind, inclusion: { in: KINDS }

  after_create_commit :show_on_wall
  after_create_commit -> { LiveUpdateModerationJob.perform_later(self) }

  def host? = user.admin? || user.super_admin?

  def take_down!
    update_columns(removed: true)
    Turbo::StreamsChannel.broadcast_remove_to(live_event, :wall, target: ActionView::RecordIdentifier.dom_id(self))
  end

  private

  def show_on_wall
    Turbo::StreamsChannel.broadcast_prepend_to(live_event, :wall, target: "live_updates",
                                                                 partial: "live_updates/update", locals: { update: self })
  end
end
