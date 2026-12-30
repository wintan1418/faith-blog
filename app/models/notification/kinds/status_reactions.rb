# frozen_string_literal: true

# "Ada reacted 🙏 to your status", or "Ada and 3 others reacted to your status"
# (one alert per status, refreshed as reactions come in; see StatusReaction).
class Notification::Kinds::StatusReactions < Notification::Kind
  kind :status_reaction, icon: "heart", path: -> { routes.status_viewer_path(user.username, status: notifiable_id) } do
    others = notifiable.try(:reactions_count).to_i - 1
    others.positive? ? several_reacted(others) : one_reacted
  end

  private

  def several_reacted(others)
    who = "#{actor_name} and #{others} #{others == 1 ? 'other' : 'others'}"
    return "#{who} are praying for you#{e(" 🙏")}" if notifiable.try(:prayer_request?)

    "#{who} reacted to your status"
  end

  def one_reacted
    kind = notifiable.try(:status_reactions)&.find_by(user_id: actor_id)&.kind
    mark = Status::REACTIONS[kind]
    label = Status::REACTION_LABELS[kind]
    if label == "I prayed" then "#{actor_name} prayed for you#{e(" 🙏")}"
    elsif label then "#{actor_name} is rooting for you#{e(" 💪")}"
    else "#{actor_name} reacted#{e(" #{mark}") if mark} to your status"
    end
  end
end
