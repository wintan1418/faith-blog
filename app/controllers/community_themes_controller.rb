# frozen_string_literal: true

# A person picks how their community workspaces look, and how large the words
# are. The page has already changed by the time this answers
# (community_theme_controller.js); this remembers the choice for next time and
# on their other devices.
class CommunityThemesController < ApplicationController
  before_action :authenticate_user!

  def update
    changes = {}
    changes[:community_theme] = params[:theme].to_s if params.key?(:theme)
    changes[:community_text_size] = params[:text_size].to_s if params.key?(:text_size)
    return head(:unprocessable_content) unless changes.any? && valid?(changes)

    current_user.update_columns(changes)
    respond_to do |format|
      format.html { redirect_back fallback_location: communities_path, notice: "Saved. Only you see this." }
      format.any { head :no_content }
    end
  end

  private

  def valid?(changes)
    (!changes.key?(:community_theme) || CommunityTheme.valid?(changes[:community_theme])) &&
      (!changes.key?(:community_text_size) || CommunityTheme.size_slugs.include?(changes[:community_text_size]))
  end
end
