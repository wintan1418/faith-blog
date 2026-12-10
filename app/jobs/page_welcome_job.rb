# frozen_string_literal: true

# Brethreign's welcome to a page its leader has just claimed (PageWelcome).
class PageWelcomeJob < ApplicationJob
  queue_as :default

  def perform(page)
    PageWelcome.deliver(page)
  end
end
