module NotificationsHelper
  # Alerts that say the same thing about the same place fold into one row:
  # "Priya, Marcus and 3 others posted in “Northwind Labs”" instead of five rows.
  # Only runs next to each other fold, so the list keeps its time order.
  BUNDLED_TYPES = %w[community_breath].freeze

  AlertBundle = Data.define(:lead, :rest) do
    def all = [ lead, *rest ]
    def many? = rest.any?
    def unread? = all.any?(&:unread?)
    def ids = all.map(&:id)
    def actors = all.filter_map(&:actor).uniq
  end

  def alert_bundles(notifications)
    notifications.each_with_object([]) do |n, bundles|
      last = bundles.last
      if last && same_bundle?(last.lead, n)
        bundles[-1] = AlertBundle.new(lead: last.lead, rest: last.rest + [ n ])
      else
        bundles << AlertBundle.new(lead: n, rest: [])
      end
    end
  end

  # "Priya and Marcus" / "Priya, Marcus and 3 others", then what they did.
  def alert_bundle_message(bundle)
    names = bundle.actors.map(&:display_name)
    who =
      case names.size
      when 0 then "People"
      when 1 then names.first
      when 2 then names.join(" and ")
      else "#{names.first(2).join(", ")} and #{pluralize(names.size - 2, "other")}"
      end
    "#{who} posted in #{bundle.lead.community_name_suffix} · #{pluralize(bundle.all.size, "new post")}"
  end

  private

  def same_bundle?(a, b)
    a.notification_type == b.notification_type && a.notification_type.in?(BUNDLED_TYPES) &&
      a.notifiable.respond_to?(:community_id) && b.notifiable.respond_to?(:community_id) &&
      a.notifiable.community_id == b.notifiable.community_id
  end
end
