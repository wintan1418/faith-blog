Rails.application.routes.draw do
  # Devise authentication
  devise_for :users, controllers: {
    omniauth_callbacks: "users/omniauth_callbacks",
    registrations: "users/registrations",
    sessions: "users/sessions",
    passwords: "users/passwords",
    unlocks: "users/unlocks"
  }

  # Account security: the sign-in check ("Is this you?" / authenticator code),
  # verifying an email address, and "Wasn't you? Secure your account".
  resource :sign_in_check, only: %i[show create destroy], path: "users/sign_in/check",
                           controller: "users/sign_in_checks" do
    post :resend
  end
  resource :email_verification, only: %i[show create update], path: "verify-email"
  get "verify-email/:token", to: "email_verifications#confirm", as: :confirm_email_verification,
                             constraints: { token: /[A-Za-z0-9_\-]{20,100}/ }
  get "secure-account/:token", to: "secure_accounts#show", as: :secure_account, constraints: { token: /[^\/]+/ }
  post "secure-account/:token", to: "secure_accounts#create", constraints: { token: /[^\/]+/ }

  # Root path
  root "home#index"

  # Dynamic, accent-tinted OG image for social shares.
  get "og.svg", to: "og#show", as: :og_image, defaults: { format: :svg }
  # /sitemap.xml is an index of the sitemaps below (pages, then scripture).
  get "sitemap.xml", to: "sitemaps#show", as: :sitemap, defaults: { format: :xml }
  get "sitemaps/pages.xml", to: "sitemaps#pages", as: :pages_sitemap, defaults: { format: :xml }
  get "sitemaps/scripture-:page.xml", to: "sitemaps#scripture", as: :scripture_sitemap,
      defaults: { format: :xml }, constraints: { page: /\d+/ }
  # IndexNow key file (/<key>.txt); the controller 404s any other name.
  get ":indexnow_key", to: "index_now_keys#show", as: :indexnow_key, format: false,
                       constraints: { indexnow_key: /[A-Za-z0-9\-]{8,128}\.txt/ }

  # Static pages
  get "about", to: "pages#about"
  # What Communities are, for someone deciding whether to move their group here.
  get "for-communities", to: "pages#communities", as: :for_communities
  patch "community-theme", to: "community_themes#update", as: :community_theme
  # Brethreign Tomorrow: the public tour of what we're building next.
  get "future", to: "future#show", as: :future
  # Christmas 2026: carols on the way and the 12 Days of Christmas (Christmas2026). Remove after the season.
  get  "christmas", to: "christmas#show", as: :christmas
  post "christmas/status", to: "christmas#share_status", as: :christmas_status
  get "roadmap", to: redirect("/future", status: 301)
  get "give", to: "giving#show", as: :give
  get "donation", to: "giving#show", as: :donation # the same page; the header's Give button links here
  post "give", to: "giving#create"
  post "give/track", to: "giving#track", as: :give_track
  post "give/sent", to: "giving#sent", as: :give_sent # "I've sent it" after Venmo or a transfer # what visitors copy or tap on the giving page
  post "welcome/track", to: "landing_tracks#create", as: :landing_track # what visitors tap on the welcome page
  get "give/thanks", to: "giving#thanks", as: :give_thanks
  post "give/webhook", to: "giving#webhook", as: :give_webhook
  get "guidelines", to: "pages#guidelines"
  get "contact", to: "pages#contact"
  get "privacy", to: "pages#privacy"
  get "terms", to: "pages#terms"
  get "child-safety", to: "pages#child_safety", as: :child_safety

  # Main feed
  get "feed", to: "feed#index"
  get  "live/:slug",        to: "live_events#show",        as: :live_event
  get  "live/:slug/wall",   to: "live_events#wall",        as: :live_event_wall
  post "live/:slug/updates", to: "live_events#post_update", as: :live_event_updates
  post "live/:slug/checkin", to: "live_events#checkin",     as: :live_event_checkin
  post "live/:slug/cheer",   to: "live_events#cheer",       as: :live_event_cheer
  post "live/:slug/ping",    to: "live_events#ping",        as: :live_event_ping
  get "feed/trending", to: "feed#trending"
  get "feed/following", to: "feed#following"
  get "feed/threads",   to: "feed#threads"
  get "feed/updates",   to: "feed#updates"
  get "picks/:id", to: "bot_items#show", as: :bot_item_page # a shared bot pick
  get "advent", to: "advent#show", as: :advent # Advent on Brethreign, a door a day in December
  get "grateful", to: "grateful#show", as: :grateful # #31DaysOfGrateful, one thanks a day in December
  # Tech Bro's pathways: beginner to job-ready, with free resources.
  # Celebrate a milestone on the feed: a new position, a course completed, a wedding…
  get "celebrate", to: "milestones#new", as: :new_milestone
  post "celebrate", to: "milestones#create", as: :milestones

  get "pathways", to: "pathways#index", as: :pathways
  get "pathways/:slug", to: "pathways#show", as: :pathway
  post "pathways/:slug/stages/:number", to: "pathways#stage", as: :pathway_stage

  # Remote AI work guides: which platforms are really open, step by step.
  # The worldwide edition is the plain address; a country edition adds its key.
  get "remote-work", to: "remote_work#index", as: :remote_work
  constraints edition: /nigeria/ do
    get "remote-work/:edition", to: "remote_work#index", as: :remote_work_edition
    get "remote-work/:edition/:slug", to: "remote_work#show", as: :remote_work_edition_guide
  end
  get "remote-work/:slug", to: "remote_work#show", as: :remote_work_guide
  post "grateful", to: "grateful#create"
  get "together", to: "together#show", as: :together # 21 Days Together, 1-21 January 2027
  post "together/done", to: "together#done", as: :together_done
  get "feed/new_posts", to: "feed#new_posts", as: :feed_new_posts

  # Feedback surveys (Admin → Feedback): the survey page from the alert, and
  # the feed pop-up's answer / "Not now" / "Don't ask again".
  get  "feedback/:id",         to: "feedback#show",    as: :feedback_survey
  post "feedback/:id",         to: "feedback#create"
  post "feedback/:id/snooze",  to: "feedback#snooze",  as: :snooze_feedback_survey
  post "feedback/:id/decline", to: "feedback#decline", as: :decline_feedback_survey

  # Who's online: heartbeat from the signed-in layout, and the feed's "Online now" row.
  post "presence/ping", to: "presence#ping", as: :presence_ping
  get "presence/strip", to: "presence#strip", as: :presence_strip

  # Wall of Answered Prayers — public celebration of every answered chain.
  get "answered", to: "answered_prayers#index", as: :answered_prayers

  # Communities (they grew out of Prayer Circles): private groups with a
  # stream and a shared prayer list, joined by invite link only. The invite is
  # brethreign.com/c/<code>: GET shows the community (and, to someone new, a
  # way to join Brethreign); joining is a POST (a GET must never change state:
  # link previews and prefetchers follow links).
  get "c/:code", to: "communities#join_confirm", as: :community_invite, constraints: { code: /[A-Za-z0-9]+/ }
  post "c/:code", to: "communities#join", constraints: { code: /[A-Za-z0-9]+/ }
  # A community's public page (only when its leaders switch it on): what it
  # is and when it meets, with a way to ask to join.
  get "g/:slug", to: "community_pages#show", as: :community_page
  post "g/:slug/request", to: "community_pages#request_join", as: :community_page_request
  # Admin → Outreach emails: the tracked start link and the opt-out.
  get  "start/:token", to: "outreach_starts#show", as: :outreach_start
  # A prepared page's private claim link (Admin → Outreach → Prepare a page).
  get  "claim/:token", to: "page_claims#show", as: :page_claim, constraints: { token: /[A-Za-z0-9_-]{16,64}/ }
  post "claim/:token", to: "page_claims#create", constraints: { token: /[A-Za-z0-9_-]{16,64}/ }
  get  "outreach/opt-out/:token", to: "outreach_opt_outs#show", as: :outreach_opt_out
  post "outreach/opt-out/:token", to: "outreach_opt_outs#create"
  resources :communities, param: :slug, only: [ :index, :show, :create, :destroy ] do
    member do
      delete :leave
      post :rotate_invite
      delete "members/:user_id", action: :remove_member, as: :remove_member
      patch "members/:user_id/role", action: :set_role, as: :member_role
      patch :alerts
      patch :describe
      get :poster
      post :intro
      post :read_all
      patch :settings
      post :import_chat
      get :older
      post :groups, action: :create_group
      post "groups/:group_slug/join", action: :join_group, as: :join_group
      post "requests/:request_id", action: :accept_request, as: :accept_request
      delete "requests/:request_id", action: :decline_request, as: :decline_request
    end
    resources :breaths, controller: "community_breaths", only: [ :show, :create, :update, :destroy ] do
      member do
        post :pin
        delete :pin, action: :unpin
        post :save
        post :vote
        post :close_poll
        post :must_read
        delete :must_read, action: :not_must_read
        post :ack
        post :react, to: "community_reactions#toggle", defaults: { on: "breath" }
      end
      # The thread under a post.
      resources :replies, controller: "community_replies", only: [ :create, :update, :destroy ] do
        post :react, on: :member, to: "community_reactions#toggle", defaults: { on: "reply" }
      end
    end
    resources :invites, controller: "community_invites", only: :create
    resources :channels, controller: "community_channels", only: [ :create, :update, :destroy ] do
      post :mute, on: :member
    end
    resources :events, controller: "community_events", only: [ :create, :destroy ] do
      member do
        post :rsvp
        post :checkin
        post "slots/:slot_id", action: :claim, as: :slot
      end
    end
    resources :checkins, controller: "community_checkins", only: [ :create, :update ]
    resources :asks, controller: "community_asks", only: [ :create, :destroy ] do
      post :close, on: :member
    end
    resources :prayers, controller: "community_prayers", only: [ :create, :destroy ] do
      member do
        post :amen
        post :answered
      end
    end
  end
  # Old Prayer Circle links (shared invites, bookmarks, the apps' menus) keep working.
  get "circles/join/:code", to: redirect { |p, _| "/c/#{p[:code]}" }, constraints: { code: /[A-Za-z0-9]+/ }
  get "circles", to: redirect("/communities")
  get "circles/:slug", to: redirect { |p, _| "/communities/#{p[:slug]}" }

  # Rooms
  # Room ideas: members suggest a Room, others vote it up, staff open it.
  # Before resources :rooms, so /rooms/ideas isn't read as a Room called "ideas".
  resources :room_ideas, only: [ :create ], path: "rooms/ideas" do
    member do
      post :vote
      delete :vote, action: :unvote
      post :open
      post :decline
    end
  end
  resources :rooms, only: [ :index, :show ] do
    member do
      post :join
      delete :leave
    end
    resources :posts, only: [ :index ], module: :rooms
    # Room champions: hosts pick up to three members each month.
    resources :champions, only: [ :create, :destroy ], module: :rooms
    # A Room going live for a while (hosts and staff).
    resource :live, only: [ :create, :destroy ], module: :rooms
  end

  # Posts
  resources :posts do
    collection do
      post :check_gentleness
      post :suggest_scripture
      post :brotherly
      get :series_suggestion
    end
    member do
      post :feature
      post :unfeature
      get  :reactions
      get  :inline_thread
      post :join_prayer_chain
      delete :leave_prayer_chain
      post :mark_prayer_answered
    end
    resources :comments, only: [ :create, :update, :destroy ] do
      member do
        post :reply
      end
    end
    resource :bookmark, only: [ :create, :destroy ]
    resource :reshare, only: [ :create, :destroy ]
  end

  # Series: a writer's multi-part breaths in order (/series/the-whole-man).
  resources :series, only: [ :show, :update, :destroy ], param: :slug do
    resources :parts, controller: "series_parts", only: [ :destroy ] do
      patch :move, on: :member
    end
    resource :follow, controller: "series_follows", only: [ :create, :destroy ]
  end

  # Sharing a breath outside: the image sheet's data, the short link printed
  # on the image (and in its QR code), and the link-preview card.
  get "posts/:id/share_card", to: "share_cards#show", as: :post_share_card, defaults: { format: :json }
  get "share/qr", to: "share_cards#qr", as: :share_qr, defaults: { format: :json }
  # "Write a trailer": a short AI teaser to share with the link (ShareTrailersController).
  get "posts/:id/trailer", to: "share_trailers#show", as: :post_trailer, defaults: { format: :json }
  post "posts/:id/trailer", to: "share_trailers#create", defaults: { format: :json }
  get "b/:code(/:ref)", to: "short_links#show", as: :short_post,
                        constraints: { code: /[0-9a-z]{1,12}/, ref: /[A-Za-z0-9_]{1,30}/ }
  get "og/posts/:id.:format", to: "post_og_images#show", as: :post_og_image, constraints: { format: "jpg" }

  # Pages: churches, ministries, fellowships, businesses, schools, NGOs and
  # communities. /pages is the directory; a page lives at /p/<handle>.
  get "pages", to: "org_pages#index", as: :pages_directory
  get "pages/new", to: "org_pages#new", as: :new_org_page
  post "pages", to: "org_pages#create", as: :org_pages
  get "pages/handle", to: "org_pages#handle_check", as: :org_page_handle_check, defaults: { format: :json }
  get "og/pages/:handle.:format", to: "page_og_images#show", as: :page_og_image,
                                  constraints: { format: "jpg", handle: /[A-Za-z0-9_]{1,30}/ }
  scope "p/:handle", constraints: { handle: /[A-Za-z0-9_]{1,30}/ } do
    get "/", to: "org_pages#show", as: :org_page
    patch "/", to: "org_pages#update"
    get "about", to: "org_pages#show", defaults: { tab: "about" }, as: :about_org_page
    get "people", to: "org_pages#show", defaults: { tab: "people" }, as: :people_org_page
    get "manage", to: "org_pages#manage", as: :manage_org_page
    post "verification", to: "org_pages#request_verification", as: :org_page_verification
    post "follow", to: "page_follows#create", as: :org_page_follow
    delete "follow", to: "page_follows#destroy"
    post "team", to: "page_memberships#create", as: :org_page_team
    patch "team/:id", to: "page_memberships#update", as: :org_page_team_member
    delete "team/:id", to: "page_memberships#destroy"
    post "team/:id/accept", to: "page_memberships#accept", as: :accept_org_page_invite
    post "transfer", to: "page_memberships#transfer", as: :transfer_org_page
    post "drafts/:id/publish", to: "page_drafts#publish", as: :publish_org_page_draft
    delete "drafts/:id", to: "page_drafts#destroy", as: :org_page_draft
  end

  # Likes (polymorphic)
  post "likes/:likeable_type/:likeable_id", to: "likes#create", as: :likes
  delete "likes/:likeable_type/:likeable_id", to: "likes#destroy", as: :unlike
  resources :reports, only: [ :create ]

  # Statuses: 24-hour text and photo posts (strip on the feed, full-screen viewer).
  resource :status_settings, only: %i[show update], path: "statuses/settings"
  resources :close_friends, only: %i[create destroy], path: "statuses/close-friends", param: :user_id
  resources :status_mutes, only: %i[create destroy], path: "statuses/mutes", param: :user_id
  # "Share to Brethreign" from another app (the phone apps open this page).
  get "share", to: "share_inbox#show", as: :share_inbox
  get  "statuses/share/new", to: "status_shares#new", as: :new_status_share
  post "statuses/share", to: "status_shares#create", as: :status_shares
  resources :statuses, only: %i[new create destroy] do
    member do
      post :view
      post :react
      post :reply
      post :reshare
      post :report
      get :viewers
    end
  end
  resources :reels, only: %i[index show new create destroy] do
    member do
      post :like
      post :save
      post :view
      get :recipients, path: "send"
      post :send_to, path: "send"
    end
    resources :comments, controller: "reel_comments", only: %i[index create destroy] do
      post :like, on: :member
    end
  end
  get "status/:username", to: "statuses#show", as: :status_viewer, constraints: { username: %r{[^/.]+} }

  # Mentions autocomplete
  get "mentions", to: "users#mentions"

  # GIF picker (Klipy, called from the server so the key stays private).
  get "gifs", to: "gifs#index", as: :gifs, defaults: { format: :json }
  get "gifs/trending", to: "gifs#trending", as: :trending_gifs, defaults: { format: :json }

  # User profiles
  # Skill endorsements (from connections) and the digital business card.
  post "u/:username/endorse", to: "endorsements#create", as: :endorse_skill
  delete "u/:username/endorse", to: "endorsements#destroy", as: :unendorse_skill
  # Personal invite link ("Come join the conversation") and the page members share it from.
  get "join/:username", to: "joins#show", as: :join_invite, constraints: { username: %r{[^/.]+} }
  get "invite", to: "invitations#index", as: :invite_friends
  get "in/:username", to: "cards#show", as: :card, constraints: { username: %r{[^/.]+} }
  patch "in/:username/style", to: "cards#style", as: :card_style, constraints: { username: %r{[^/.]+} }
  get "in/:username/share.png", to: "cards#share_image", as: :card_share_image, constraints: { username: %r{[^/.]+} }, defaults: { format: :png }

  # A piece of work on someone's Portfolio tab.
  get "u/:username/work/:id", to: "portfolio_items#show", as: :portfolio_work
  resources :users, only: [ :show ], param: :username, path: "u" do
    member do
      post :follow
      delete :unfollow
      get :followers
      get :following
      get :posts
      get :peek # the small profile card that pops up over a name or photo
    end
  end

  # Resources section
  namespace :resources do
    root to: "home#index"
  end

  resources :resource_items, path: "resources", as: :resources_items

  resources :resource_categories, only: [ :index, :show ]

  # Bookmarks
  get "bookmarks", to: "bookmarks#index"
  get "drafts", to: "drafts#index", as: :drafts
  get "scripture/lookup", to: "scripture#show", as: :scripture_lookup
  # Scripture pages — a living concordance: the verse + every breath that
  # carries it. Declared after /scripture/lookup so "lookup" never parses
  # as a slug.
  get "scripture", to: "scripture_pages#index", as: :scripture_index
  get "scripture/:slug", to: "scripture_pages#show", as: :scripture_page, constraints: { slug: /[A-Za-z0-9\-_]+/ }
  post "bible/search", to: "bible#search", as: :bible_search

  # Games / leaderboard
  get  "games",                  to: "games#index",            as: :games
  get  "games/quiz",             to: "games#quiz",             as: :games_quiz
  # Live quiz matches between two members (QuizDuel).
  resources :quiz_duels, path: "games/duels", only: %i[new create show] do
    member do
      post :join
      post :answer
      post :claim
      post :cancel
      post :rematch
    end
  end
  # Fellowship: two members read passages together (FellowshipGame).
  get "fellowship", to: "fellowship_games#new", as: :fellowship
  resources :fellowship_games, path: "fellowship", only: %i[create show] do
    member do
      post :join
      post :cancel
      post :amen
      post :listen
      post :read
      post :answer
      post :react
      post :next, action: :next_passage
      post :leave
      post :prayer
      post :prayed
      post :again
    end
  end
  post "games/quiz/generate",    to: "games#quiz_generate",    as: :games_quiz_generate
  post "games/quiz/submit",      to: "games#quiz_submit",      as: :games_quiz_submit
  post "games/quiz/flag",        to: "games#quiz_flag",        as: :games_quiz_flag
  post "impressions", to: "impressions#create", as: :impressions # breaths seen on the feed
  get  "games/word-hunt",        to: "word_hunts#show",        as: :word_hunt
  post "games/word-hunt/find",   to: "word_hunts#find",        as: :word_hunt_find
  get  "games/chess",            to: "games#chess",            as: :games_chess
  post "games/chess/solved",     to: "games#chess_solved",     as: :games_chess_solved
  get  "games/chess/practice",   to: "games#chess_practice",   as: :games_chess_practice
  get  "games/history",          to: "games#history",          as: :games_history
  post "games/history/generate", to: "games#history_generate", as: :games_history_generate
  post "games/history/submit",   to: "games#history_submit",   as: :games_history_submit

  get  "games/character_match",          to: "games#character_match",          as: :games_character_match
  post "games/character_match/generate", to: "games#character_match_generate", as: :games_character_match_generate
  post "games/character_match/submit",   to: "games#character_match_submit",   as: :games_character_match_submit

  get  "games/reference_scramble",          to: "games#reference_scramble",          as: :games_reference_scramble
  post "games/reference_scramble/generate", to: "games#reference_scramble_generate", as: :games_reference_scramble_generate
  post "games/reference_scramble/submit",   to: "games#reference_scramble_submit",   as: :games_reference_scramble_submit

  get  "games/verse_memory",          to: "games#verse_memory",          as: :games_verse_memory
  post "games/verse_memory/generate", to: "games#verse_memory_generate", as: :games_verse_memory_generate
  post "games/verse_memory/submit",   to: "games#verse_memory_submit",   as: :games_verse_memory_submit

  get  "games/pic_word",          to: "games#pic_word",          as: :games_pic_word
  post "games/pic_word/generate", to: "games#pic_word_generate", as: :games_pic_word_generate
  post "games/pic_word/submit",   to: "games#pic_word_submit",   as: :games_pic_word_submit

  # Church History Arena — explore figures across eras
  get  "history",                to: "church_history#index",     as: :church_history
  get  "history/figure/:slug",   to: "church_history#figure",    as: :church_history_figure
  get  "history/era/:era",       to: "church_history#chronicle", as: :church_history_chronicle

  # "Have you read your Bible today?" (feed card, chapter pages, settings sheet).
  post  "bible-today/read", to: "daily_bible#read", as: :daily_bible_read
  patch "bible-today", to: "daily_bible#update", as: :daily_bible
  post  "bible-today/amen", to: "daily_bible#amen", as: :daily_bible_amen
  post  "bible-today/card", to: "daily_bible#card", as: :daily_bible_card
  post  "bible-today/zone", to: "daily_bible#zone", as: :daily_bible_zone
  get   "bible-today/share/new", to: "daily_bible#new_share", as: :new_daily_bible_share
  post  "bible-today/share", to: "daily_bible#share", as: :daily_bible_share
  patch "bible-today/notes", to: "daily_bible#notes", as: :daily_bible_notes
  # "Start your daily reading" on a shared reading card: the plan picker.
  get   "bible-today", to: "daily_bible#start", as: :daily_bible_start

  resources :reading_plans, only: [ :index, :show ], param: :slug do
    member do
      post :start
      post :check_in
      delete :leave
    end
  end

  # Notifications
  resources :notifications, only: [ :index ] do
    collection do
      post :mark_all_read
      get  :popover
    end
    member do
      post :mark_read
      get  :visit
    end
  end
  resources :invitations, only: [ :index, :create ] do
    member do
      post :resend
    end
    collection do
      post :bulk
    end
  end

  # Search
  get "search", to: "search#index"
  get "search/suggest", to: "search#suggest", as: :search_suggest
  delete "search/recent", to: "search#clear_recent", as: :search_recent
  # The blog (public).
  get "blog", to: "blog#index", as: :blog
  get "blog/feed.xml", to: "blog#feed", as: :blog_feed, defaults: { format: :rss }
  get "blog/:slug", to: "blog#show", as: :blog_article, constraints: { slug: /[a-z0-9-]+/ }
  # Development only: the cover art page that bin/render-blog-covers screenshots.
  get "blog/:slug/cover", to: "blog#cover", constraints: { slug: /[a-z0-9-]+/ } if Rails.env.development?

  get "people", to: "users#index", as: :people
  # "Breathers around you": members nearby who chose to be found (city level only).
  # Who viewed your profile (owner only).
  get "me/profile-views", to: "profile_views#index", as: :profile_views
  # Local time: the device reports its time zone.
  patch "me/time_zone", to: "my_time_zones#update", as: :my_time_zone
  # People by country: confirm or change "Are you in ...?", or "Not now" for 30 days.
  patch "me/country", to: "my_countries#update", as: :my_country
  post "me/country/later", to: "my_countries#later", as: :later_my_country
  delete "me/country/later", to: "my_countries#undo_later", as: :undo_later_my_country
  patch "me/city", to: "my_cities#update", as: :my_city
  # Not now is a second button in the city form, so it can arrive as PATCH.
  match "me/city/later", to: "my_cities#later", as: :later_my_city, via: %i[post patch]
  delete "me/city/later", to: "my_cities#undo_later", as: :undo_later_my_city

  get "around", to: "around#show", as: :around
  patch "around", to: "around#update"
  get "around/city", to: "around#city", as: :city_around
  post "around/hello", to: "around#hello", as: :around_hello
  # City picker type-ahead and "Use my location" (POST, so the position never sits in a URL).
  get "cities", to: "cities#index", as: :cities, defaults: { format: :json }
  post "cities/nearest", to: "cities#nearest", as: :nearest_city, defaults: { format: :json }
  get "people/suggested", to: "users#suggested", as: :suggested_people
  # Brethren Packs: lists of people to share and follow in one tap.
  resources :packs, controller: "brethren_packs", param: :slug do
    member do
      post :follow_all
      post :add_member
      delete :remove_member
      patch :feature
    end
  end

  # Settings
  namespace :settings do
    get "/", to: redirect("/settings/profile/edit")
    resource :profile, only: [ :edit, :update ]
    resource :account, only: [ :edit, :update, :destroy ] do
      get :delete # confirmation screen before destroy
    end
    resource :notifications, only: [ :edit, :update ]
    resource :welcome_team, only: :update # join or leave the welcome team (first-breath alerts)
    resource :feed, only: :update, controller: "feed_mix" # "Make your feed yours": the categories in the main feed
    resource :privacy, only: [ :edit, :update ] do
      post :dismiss_contact_notice
    end
    # Security: email verification, two-step login, devices & sessions.
    resource :security, only: :show
    resource :two_factor, only: %i[new create destroy] do
      post :recovery_codes
      get :recovery_codes, action: :show_recovery_codes # shown once, right after they're made
    end
    resources :devices, only: :destroy do
      delete :others, on: :collection, action: :destroy_others
    end
    resource :email_change, only: %i[show update destroy] do
      post :resend
    end
    resource :updates, only: [ :update ] # which Updates bots a member sees
    resource :brethren_card, only: [ :edit, :update ]
    resource :professional, only: [ :edit, :update ]
    resources :experiences, only: [ :new, :create, :edit, :update, :destroy ]
    resources :educations, only: [ :new, :create, :edit, :update, :destroy ]
    resources :certifications, only: [ :new, :create, :edit, :update, :destroy ]
    resources :languages, only: [ :create, :destroy ]
    resources :portfolio_items, except: [ :show ] do
      patch :move, on: :member
    end
    resource :linkedin_import, only: [ :new, :create ] do
      post :apply
    end
    resource :dark_mode, only: [ :update ]
    resource :accent,    only: [ :edit, :update ]
    resource :background_rain, only: [ :update ]
    resource :lively_motion, only: [ :update ]
    # Personal API tokens for posting from other tools (/developers explains).
    resources :api_tokens, only: [ :index, :create, :destroy ], path: "api"
  end

  # The posting API: token auth, JSON, no sessions (docs at /developers).
  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get "me", to: "me#show"
      resources :posts, only: [ :index, :show, :create, :update, :destroy ]
    end
    # Anything else under /api answers in JSON too.
    match "*path", to: "v1/errors#not_found", via: :all, format: false
  end
  get "developers", to: "developers#show", as: :developers
  get "api", to: redirect("/developers") # people guess /api for the docs

  # Brethren Card & Connection Requests
  resources :brethren_cards, only: [ :show ], param: :username
  # "Share my contact": the people a member chose to share their contact details with.
  resources :contact_shares, only: [ :create, :destroy ]
  resources :suggestion_dismissals, only: [ :create ]
  resources :connection_requests, only: [ :index, :create ] do
    member do
      post :accept
      post :decline
    end
  end
  get "my-connections", to: "connection_requests#connections", as: :my_connections

  get "inbox/search", to: "conversations#search", as: :inbox_search
  # The desktop Messages chip's drawer: recent chats (shared/_inbox_chip).
  get "inbox/drawer", to: "conversations#drawer", as: :inbox_drawer
  get "unread_counts", to: "unread_counts#show", as: :unread_counts
  resources :conversations, path: "inbox", only: [ :index, :show, :new, :create ] do
    member do
      post :archive
      post :mark_read
      get :earlier
      get :newer
    end
    # Send later: write now, deliver at a chosen time.
    resources :scheduled_messages, path: "later", only: [ :create ]
    resources :messages, only: [ :create, :update, :destroy ] do
      member do
        get :forward, action: :pick_forward # choose chats to forward to
        post :forward
      end
      # A file from the message, saved under its original name (participants only).
      # The name in the URL is only for the phone's download list; the id decides.
      get "files/:id/:filename", to: "message_files#show", as: :file, format: false, constraints: { filename: %r{[^/]+} }
    end
  end
  resources :scheduled_messages, path: "inbox/later", only: [ :update, :destroy ] do
    post :send_now, on: :member
  end
  resources :message_blocks, only: [ :create, :destroy ], param: :user_id

  # "Share your story": a member's testimonial for the homepage.
  get "story", to: "testimonials#edit", as: :testimonial
  patch "story", to: "testimonials#update"
  # "Get the app" waitlist on the welcome page (open to signed-out visitors).
  post "waitlist", to: "app_waitlist_entries#create", as: :waitlist
  # Shareable link straight to the app waitlist: brethreign.com/waitlist (also /app).
  get "waitlist", to: "app_waitlist_entries#new", as: :join_waitlist
  resources :ambassadors, only: %i[create] do
    get :thanks, on: :collection
  end
  get "ambassadors", to: "ambassadors#new"
  get "waitlist/leave/:token", to: "app_waitlist_entries#leave", as: :leave_waitlist
  post "waitlist/leave/:token", to: "app_waitlist_entries#destroy"
  # One link for flyers and QR codes: the right store for the phone, or both on a computer.
  get "welcome-classic", to: "home#classic", as: :classic_home
  get "home-preview", to: redirect("/") # where the new home page was previewed
  get "download", to: "app_downloads#show", as: :app_download
  get "app", to: "app_downloads#show"
  # Product Hunt: the launch page, and its reviews (short links for flyers and messages).
  get "ph", to: redirect("https://www.producthunt.com/posts/brethreign", status: 302)
  get "review", to: redirect("https://www.producthunt.com/products/brethreign/reviews", status: 302)

  # Admin namespace
  namespace :admin do
    root to: "dashboard#index"
    resources :giving_gifts, path: "giving", only: %i[index create update]
    resources :prepared_pages, path: "outreach/pages", param: :handle, only: %i[new create show] do
      member do
        post :revoke
        post :new_link, path: "link"
        post :welcome
      end
    end
    resources :outreach_invites, path: "outreach" do
      post :send_now, on: :member
      post :create_link, on: :collection, path: "links"
    end
    resources :testimonials, only: %i[index update]
    resources :toons, only: %i[index new create destroy]
    get "work-space", to: "team#show", as: :team
    resources :ambassador_applications, only: %i[index update], path: "ambassadors"
    resources :app_waitlist_entries, only: :index, path: "app-waitlist" do
      post "notify/:platform", on: :collection, action: :notify, as: :notify, constraints: { platform: /ios|android/ }
    end
    resources :city_changes, only: :index, path: "city-changes"
    resources :pages, only: %i[index show], param: :handle do
      member do
        post :verify
        post :unverify
        post :decline
        post :suspend
        post :reinstate
      end
    end
    get "online", to: "online#index", as: :online
    get "joins", to: "joins#index", as: :joins # where new members join from
    resources :friday_nights, path: "friday-night-live", only: %i[index update]
    resources :live_events, path: "live", except: %i[show destroy] do
      member do
        post :end_now
        post :extend_hour
        post :announce
        delete "updates/:update_id", action: :remove_update, as: :remove_update
      end
    end
    get "bots", to: "bots#index", as: :bots
    get "trailer", to: "trailers#show", as: :trailer
    get "search-insights", to: "search_insights#show", as: :search_insights
    resource :seo, only: :show, controller: "seo", path: "seo" do
      post :refresh
      post :sitemap
      post :inspect_url, path: "inspect"
      post :index_now, path: "indexnow"
    end
    resource :push_test, only: [ :show, :create ], path: "push-test"
    resource :app_release, only: [ :edit, :update ], path: "app-versions" do
      post :remind
    end
    post "bots/refresh", to: "bots#refresh", as: :refresh_bots
    patch "bots/sources/:id/toggle", to: "bots#toggle_source", as: :toggle_bot_source
    patch "bots/items/:id/toggle", to: "bots#toggle_item", as: :toggle_bot_item
    patch "bots/items/:id/review", to: "bots#review", as: :review_bot_item
    post "bots/screen", to: "bots#add_screen", as: :add_screen_pick
    resources :users do
      member do
        post :suspend
        post :activate
        post :make_moderator
        post :make_admin
        patch :staff
        patch :staff_areas
        get :security
        get :breaths
        post :resend_verification
        post :reset_two_factor
      end
    end
    resources :rooms
    resources :posts do
      post :unpin_all, on: :collection
      member do
        post :feature
        post :unfeature
      end
    end
    resources :resources do
      member do
        post :approve
        post :reject
      end
    end
    resources :statuses, only: [ :index ] do
      member { post :remove }
    end
    resources :reports, only: [ :index, :show ] do
      member do
        post :resolve
        post :dismiss
        post :retire_question
        get :edit_question
        patch :update_question
      end
    end
    resources :bible_verses do
      member { post :toggle }
    end
    resources :golden_breaths do
      member { post :toggle }
    end
    resources :moderation_reviews, only: [ :index, :show ] do
      member do
        post :decide
        post :copilot
      end
      collection do
        post :release_post
      end
    end
    resources :broadcasts do
      member do
        post :send_now
      end
    end
    resources :announcements, only: [ :index, :new, :create, :destroy ]
    resources :celebrations, except: :show do
      member do
        patch :activate
        patch :deactivate
      end
      collection do
        post :seed_presets
        patch :auto_activate
      end
    end
    resources :feedback_campaigns, path: "feedback" do
      member do
        post :launch
        post :close
      end
    end

    # The Office: the founder's AI assistant.
    get "office", to: "office/conversations#index", as: :office
    namespace :office do
      resources :conversations, only: [ :show, :create, :update, :destroy ] do
        collection { post :import }
        member do
          post :retry
          get :refresh
        end
        resources :messages, only: [ :create ]
      end
      resources :cards, only: [] do
        member do
          patch :update_breath
          post :post_breath
          post :use_in_breath
          post :publish_announcement
          get :image_picker
          post :attach_image
          post :remove_image
          get :breath_picker
          post :add_to_breath
        end
      end
      resource :briefing, only: [ :show, :update ]
    end
  end

  # Web Push subscriptions — endpoint-keyed (client doesn't know its row id).
  post   "/push_subscriptions",     to: "push_subscriptions#create",  as: :push_subscriptions
  delete "/push_subscriptions",     to: "push_subscriptions#destroy"
  get    "/push_subscriptions/key", to: "push_subscriptions#key",     as: :push_subscriptions_key

  # PWA
  get "/manifest.webmanifest", to: "pwa#manifest", defaults: { format: :json }, as: :pwa_manifest
  get "/service-worker.js",    to: "pwa#service_worker"
  get "/offline",              to: "pwa#offline", as: :offline

  # Token-signed email unsubscribe links (no auth required)
  get "/email/unsubscribe/weekly-digest/:token",
      to: "email_unsubscribes#weekly_digest",
      as: :email_unsubscribes_weekly_digest

  # Mobile apps (Hotwire Native)
  post   "push_devices", to: "push_devices#create",  as: :push_devices
  delete "push_devices", to: "push_devices#destroy"

  # Native Google sign-in for the mobile apps (see Users::NativeGoogleSessionsController)
  get  "auth/google/native/start", to: "users/native_google_sessions#start", as: :native_google_start
  post "auth/google/native",       to: "users/native_google_sessions#create", as: :native_google_sign_in
  # Sign in with Apple for the iPhone app (see Users::NativeAppleSessionsController)
  get  "auth/apple/native/start",  to: "users/native_apple_sessions#start", as: :native_apple_start
  post "auth/apple/native",        to: "users/native_apple_sessions#create", as: :native_apple_sign_in

  get ".well-known/assetlinks.json", to: "well_known#assetlinks", defaults: { format: :json }
  get ".well-known/apple-app-site-association", to: "well_known#apple_app_site_association", defaults: { format: :json }
  get "apple-app-site-association", to: "well_known#apple_app_site_association", defaults: { format: :json }
  post "whats_new/:id/seen", to: "whats_new#seen", as: :seen_whats_new

  # Seeds: engagement points and ranks.
  get  "leaderboard", to: "leaderboard#index", as: :leaderboard
  get  "seeds", to: "seeds#show", as: :seeds_guide
  post "seeds/rank_seen", to: "seeds#rank_seen", as: :seeds_rank_seen
  post "dismissals", to: "dismissals#create", as: :dismissals
  # "Find your people" on the feed: one-tap Follow and Follow all.
  post "people-to-follow/all", to: "people_to_follow#all", as: :people_to_follow_all
  post "people-to-follow/:user_id", to: "people_to_follow#create", as: :people_to_follow, constraints: { user_id: /\d+/ }
  # First-run onboarding: hide or bring back the getting-started list; finish or retake the tour.
  scope "onboarding", controller: "onboarding", as: "onboarding" do
    post "hide", action: :hide, as: :hide
    get "checklist", action: :checklist, as: :checklist
    post "show", action: :show_checklist, as: :show
    post "tour/finish", action: :finish_tour, as: :finish_tour
    post "tour/restart", action: :restart_tour, as: :restart_tour
  end
  get "me", to: "me#show", as: :me
  # "Your walk": streaks, reading plan and prayers, a page of its own (phones reach it from the feed strip and the profile).
  get "walk", to: "walk#show", as: :walk
  get "configurations/ios_v1.json",     to: "configurations#ios_v1",     defaults: { format: :json }
  get "configurations/android_v1.json", to: "configurations#android_v1", defaults: { format: :json }
  # The Android app's chat layer starts on this empty page (see the app's ChatLayer).
  get "native/chat-layer", to: "configurations#chat_layer", as: :native_chat_layer

  # Health check
  get "up" => "rails/health#show", as: :rails_health_check
  # Browsers post Content Security Policy violations here (config/initializers/content_security_policy.rb).
  post "csp-reports", to: "csp_reports#create", as: :csp_reports
  # "Update the app" alerts land here and go straight to the Play Store listing.
  get "app/update", to: redirect("https://play.google.com/store/apps/details?id=com.brethreign.app", status: 302), as: :app_update_store
end
