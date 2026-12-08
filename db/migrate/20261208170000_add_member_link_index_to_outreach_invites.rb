# frozen_string_literal: true

# Each member gets one reusable "invite a leader or organisation" link
# (channel member = 2), like the founder's own link.
class AddMemberLinkIndexToOutreachInvites < ActiveRecord::Migration[8.1]
  def change
    add_index :outreach_invites, :sent_by_id, unique: true, where: "channel = 2",
              name: "index_outreach_invites_one_member_link"
  end
end
