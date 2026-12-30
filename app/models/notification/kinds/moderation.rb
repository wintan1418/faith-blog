# frozen_string_literal: true

# What moderators and reviewers decided about a member's posts, pictures and
# resources.
class Notification::Kinds::Moderation < Notification::Kind
  kind :post_blocked, icon: "shield", path: :post_or_alerts do
    "Your post couldn't be published — it appears to violate our community guidelines."
  end

  kind :post_held_for_review, icon: "shield", path: :post_or_alerts do
    "Your post is held for moderator review — we'll get back to you shortly."
  end

  kind :post_moderation_approved, icon: "checkcircle", path: :post_or_alerts do
    "Good news — your post passed moderation review and is now live."
  end

  kind :resource_approved, icon: "library", path: :resource do
    "Your resource has been approved"
  end

  kind :resource_rejected, icon: "library", path: :resource do
    "Your resource was not approved"
  end

  # What was taken down decides the words and where to fix it.
  kind :content_removed, icon: "shield", path: :removed_path do
    case notifiable
    when Status
      "#{e("🛡 ")}Your status was removed because it appears to break our community guidelines."
    when Page
      "#{e("🛡 ")}A picture on your page “#{notifiable.name}” was removed because it breaks our community guidelines. Please choose another."
    when PortfolioItem
      "#{e("🛡 ")}“#{notifiable.title.to_s.truncate(40)}” was hidden from your portfolio because it breaks our community guidelines. Edit it or remove it."
    when Comment
      "#{e("🛡 ")}Your comment was hidden because it appears to break our community guidelines."
    else
      "#{e("🛡 ")}Your profile photo was removed because it breaks our community guidelines. Please choose another."
    end
  end

  private

  def resource = routes.resources_item_path(notifiable)

  def removed_path
    case notifiable
    when Status then routes.new_status_path
    when Page then routes.manage_org_page_path(notifiable)
    when PortfolioItem then routes.edit_settings_portfolio_item_path(notifiable)
    when Comment then notifiable.post ? routes.post_path(notifiable.post) : routes.notifications_path
    else routes.edit_settings_profile_path
    end
  end
end
