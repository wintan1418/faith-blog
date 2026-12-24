# frozen_string_literal: true

# One person in a Brethren Pack.
class BrethrenPackMember < ApplicationRecord
  belongs_to :brethren_pack
  belongs_to :user

  after_create_commit { brethren_pack.refresh_members_count }
end
