# frozen_string_literal: true

# The "Brethreign Team" badge shown by the names of the founder's staff.
module TeamHelper
  def team_badge(user, compact: false)
    return unless user&.team_member?

    title = user.staff_title.presence || "Brethreign Team"
    tag.span(class: [ "team-badge", ("team-badge--compact" if compact) ], title: title, aria: { label: title }) do
      safe_join([ render_icon("badgecheck", classes: "team-badge-icon"), tag.span(compact ? "Team" : title, class: "team-badge-label") ])
    end
  end
end
