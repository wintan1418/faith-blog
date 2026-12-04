# frozen_string_literal: true

# Brotherly, the writing helper, in every comment and reply box. Each box gets
# the composer-assistant controller with these values; the daily count is
# looked up once per request, not once per comment on the page.
module BrotherlyHelper
  def brotherly_left
    return 0 unless user_signed_in?

    @brotherly_left ||= BrotherlyUse.remaining(current_user)
  end

  def brotherly_comment_data(extra_controllers = nil)
    {
      controller: [ extra_controllers, "composer-assistant" ].compact.join(" "),
      composer_assistant_brotherly_url_value: brotherly_posts_path,
      composer_assistant_brotherly_left_value: brotherly_left,
      composer_assistant_noun_value: "reply"
    }
  end
end
