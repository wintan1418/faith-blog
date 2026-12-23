# The side menu inside the iOS and Android apps. The apps draw it natively (a
# drawer that slides in from the left) but read what goes in it from the page,
# so the menu can change here without a new app release.
module NativeMenuHelper
  # Rows are [title, icon, path-or-action]. A symbol is an action the app runs
  # by clicking the page's matching data-native-action button.
  def native_menu_payload(user = current_user)
    requests = user.pending_connection_requests_count.to_i
    sections = [
      [
        [ "Profile", "user", user_path(user.username) ],
        [ "Bookmarks", "bookmark", bookmarks_path ],
        [ "Connections", "users", my_connections_path ],
        [ "Connection requests", "userplus", connection_requests_path, requests ],
        [ "People", "usersearch", people_path ],
        [ "Communities", "handshake", communities_path ],
        [ "Pages", "building", pages_directory_path ],
        [ "Drafts", "pen", drafts_path ],
        [ "Invite friends", "mail", invite_friends_path ]
      ],
      [
        [ "Search", "search", search_path ],
        [ "Open Bible", "bible", :bible ],
        [ "Reading plans", "calendar", reading_plans_path ],
        [ "Answered Prayers", "answered", answered_prayers_path ],
        [ "Library", "library", resources_root_path ],
        [ "Games", "games", games_path ],
        [ "Leaderboard", "trophy", leaderboard_path ],
        [ "Career pathways", "rocket", pathways_path ],
        [ "Remote AI work", "globe", remote_work_path ],
        [ "Breathers around you", "mappin", around_path ],
        [ "Church History", "church", church_history_path ],
        [ "Blog & guides", "blog", blog_path ],
        [ "Brethreign Tomorrow", "sunrise", future_path ]
      ],
      [
        [ "Settings", "settings", edit_settings_profile_path ],
        [ "Accent color", "palette", edit_settings_accent_path ],
        [ "Posting API", "link", developers_path ],
        ([ "Admin Dashboard", "dashboard", admin_root_path ] if current_user_admin?),
        ([ "Team tools", "shieldcheck", admin_moderation_reviews_path ] if !current_user_admin? && current_user.team_member?)
      ].compact
    ]

    {
      user: {
        name: user.display_name,
        handle: "@#{user.username}",
        headline: user.profile&.headline.to_s,
        initial: user.username.first.to_s.upcase,
        hue: user.username.to_s.bytes.sum % 360,
        avatar: (user.profile&.avatar&.attached? ? avatar_src(user.profile, 192).to_s : nil),
        path: user_path(user.username),
        stats: [
          { count: user.connections_count, label: "Connections", path: my_connections_path },
          { count: user.followers_count, label: "Followers", path: user_path(user.username) }
        ]
      },
      sections: sections.map { |rows| rows.map { |row| native_menu_row(*row) } }
    }
  end

  private

  def native_menu_row(title, icon, target, badge = 0)
    row = { title: title, icon: icon, d: native_icon_path(icon), badge: badge.to_i }
    target.is_a?(Symbol) ? row.merge(action: target.to_s) : row.merge(path: target)
  end

  # The icon's outline as SVG path data (24px grid), for the Android app to draw.
  def native_icon_path(name)
    path = IconHelper::ICONS[name]
    path if path && !path.start_with?("<")
  end
end
