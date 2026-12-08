# frozen_string_literal: true

# Outreach can be shared, not only emailed: a "link" invitation has a tracked
# start link and no email (the founder's own reusable link, or one made for a
# single organisation and sent on WhatsApp or LinkedIn).
class AddChannelToOutreachInvites < ActiveRecord::Migration[8.1]
  def change
    add_column :outreach_invites, :channel, :integer, null: false, default: 0
    add_column :outreach_invites, :founder_link, :boolean, null: false, default: false
    change_column_null :outreach_invites, :email, true
    change_column_null :outreach_invites, :subject, true
    change_column_null :outreach_invites, :body, true
    add_index :outreach_invites, %i[sent_by_id founder_link], unique: true, where: "founder_link", name: "index_outreach_invites_one_founder_link"
    add_column :outreach_invites, :communities_count, :integer, null: false, default: 0
  end
end
