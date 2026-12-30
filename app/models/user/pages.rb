# frozen_string_literal: true

# Pages (churches, ministries, businesses…) they help run or follow.
module User::Pages
  extend ActiveSupport::Concern

  included do
    has_many :page_memberships, dependent: :delete_all
    has_many :page_follows, dependent: :delete_all
    has_many :followed_pages, through: :page_follows, source: :page
  end

  # Pages this member may post as (owner, admin or editor), active ones only.
  def postable_pages
    @postable_pages ||= Page.listed.joins(:memberships)
                            .where(page_memberships: { user_id: id, status: PageMembership.statuses[:active] })
                            .includes(logo_attachment: :blob).order(:name).to_a
  end
end
