# frozen_string_literal: true

# A breath can sit in the feed twice: as itself and as someone's reshare. Each
# copy needs its own thread frame, or Comment on one opens the other. The
# reshared copy's frame is "thread_post_12_rs7" (reshared by member 7); the
# server answers in whichever frame asked (the Turbo-Frame header).
module InlineThreadHelper
  def thread_frame_id(post, reshared_by: nil)
    base = dom_id(post, :thread)
    return "#{base}_rs#{reshared_by.id}" if reshared_by

    asked = request&.headers&.[]("Turbo-Frame").to_s
    asked.match?(/\A#{Regexp.escape(base)}_rs\d+\z/) ? asked : base
  end
end
