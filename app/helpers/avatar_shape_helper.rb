# frozen_string_literal: true

# One class for the frame a member picked for their photo (Profile::AVATAR_SHAPES),
# added to the element that draws the round avatar (avatar_shapes.css). A circle
# adds nothing, so the existing round styles stay as they are.
module AvatarShapeHelper
  def avatar_shape_class(user_or_profile)
    profile = user_or_profile.is_a?(Profile) ? user_or_profile : user_or_profile&.profile
    key = profile&.avatar_shape_key || "circle"
    key == "circle" ? "" : "ava-shape ava-shape-#{key}"
  end
end
