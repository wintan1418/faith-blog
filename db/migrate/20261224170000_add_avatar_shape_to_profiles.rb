# frozen_string_literal: true

# The frame a member picks for their photo (Profile::AVATAR_SHAPES). Empty means a circle.
class AddAvatarShapeToProfiles < ActiveRecord::Migration[8.1]
  def change
    add_column :profiles, :avatar_shape, :string
  end
end
