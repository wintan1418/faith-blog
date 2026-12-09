# frozen_string_literal: true

# Posts written by Brethreign itself (leaderboards, Friday Night Live
# results) go out as the official Brethreign page, like the topic of the day.
module HousePost
  module_function

  def page = Page.by_handle(OfficialPage::HANDLE).first

  def poster(official = page)
    return unless official

    official.memberships.where(role: :owner, status: :active).first&.user || official.created_by
  end

  def create!(html, tag:, featured: false, title: nil)
    official = page
    author = poster(official)
    return unless official && author

    Post.create!(user: author, page: official, kind: :breath, status: :published,
                 content: html, tag_list: tag, featured: featured, title: title)
  end

  # Members who show on public boards: not staff, not house or test accounts.
  def board_user_ids(ids)
    LandingNumbers.members_scope.where(id: ids, active: true)
                  .where.not(role: User.roles.slice("admin", "super_admin").values).pluck(:id)
  end

  def h(text) = ERB::Util.html_escape(text.to_s)
end
