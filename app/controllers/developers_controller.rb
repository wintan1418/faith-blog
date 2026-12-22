# frozen_string_literal: true

# /developers: how to post to Brethreign from other tools with the posting
# API (Settings > API makes the tokens). Public, so a page owner can send it
# to whoever runs their CRM.
class DevelopersController < ApplicationController
  def show
    @max_images = Post::MAX_IMAGES
  end
end
