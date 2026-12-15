# frozen_string_literal: true

class PagesController < ApplicationController
  def about
  end

  # Communities, explained to someone deciding whether to bring their group.
  def communities
    store_location_for(:user, communities_path) unless user_signed_in?
  end

  def guidelines
  end

  def contact
  end

  def privacy
  end

  def terms
  end

  def child_safety
  end
end
