# frozen_string_literal: true

# Daily "We missed you" nudges (see WinBack).
class WinBackJob < ApplicationJob
  queue_as :bulk

  def perform = WinBack.run!
end
