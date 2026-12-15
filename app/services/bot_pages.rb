# frozen_string_literal: true

# The Pages the writing bots post as: Brethreign Briefing (news digests),
# Sports Roundup, Wordsmith (a word a day), Career Compass, the Book Club and the Fix Log. Made on first
# use, verified, and run by the owner of the official Brethreign page.
module BotPages
  SPECS = {
    briefing: { handle: "briefing", name: "Brethreign Briefing", category: "media",
                tagline: "The day's news from the US, Nigeria and around the world, in a few clear bullets.",
                about: "Twice a day, the stories that matter from the United States, Nigeria and around the world, " \
                       "summarised fairly and plainly, with a link to every source." },
    sports: { handle: "sportsroundup", name: "Sports Roundup", category: "media",
              tagline: "Results and big moments across sport, in a few quick bullets.",
              about: "Every morning: football, basketball and more from around the world, with the results, the " \
                     "big moments and a link to every source." },
    words: { handle: "wordsmith", name: "Wordsmith", category: "community",
             tagline: "A new English word every day, and a tip to speak and write better.",
             about: "One word a day: what it means, how to say it, how to use it, and a short English tip. " \
                    "Small steps to a bigger vocabulary." },
    careers: { handle: "careercompass", name: "Career Compass", category: "community",
               tagline: "Career paths that are still green: growing, not crowded, and free to start.",
               about: "Three times a week, a career path that is still growing and not yet crowded: why it's green, what the " \
                      "work is like, the skills to build, where to start for free and the job titles to search for." },
    techbro: { handle: "techbro", name: "Tech Bro", category: "community",
               tagline: "Free pathways from beginner to job-ready: software, cyber security, data, cloud, design and HR.",
               about: "Tech Bro turns the mess of free courses online into clear pathways: four stages from beginner to " \
                      "job-ready, with hand-picked free resources, real projects and job tips. Follow along at brethreign.com/pathways." },
    fixes: { handle: "fixlog", name: "Brethreign Fix Log", category: "community",
             tagline: "What went wrong, what we fixed, and when. Building Brethreign in the open.",
             about: "When something on Brethreign breaks, we say so here: what happened, who it affected and what we did " \
                    "to fix it. If you spot something that isn't working, tell us in Settings → Send feedback." },
    didyouknow: { handle: "didyouknow", name: "Did You Know?", category: "community",
                  tagline: "One surprising, true fact a day, with the source to prove it.",
                  about: "A daily dose of wonder: one fun fact about animals, space, history, language, food or the human body. " \
                         "Every fact is checked against a trusted source, and the link is always included. No myths, no fables." },
    style: { handle: "stylenotes", name: "Style Notes", category: "community",
             tagline: "Dress well, modestly and with confidence: gowns, kaftans, shoes, fabrics and care.",
             about: "Three times a week: tasteful style for men and women from cultures around the world. Types of gowns, kaftans and " \
                    "traditional dress, shoes, fabrics, colour, dressing for the occasion and caring for what you own." },
    travel: { handle: "wanderlist", name: "Wanderlist", category: "community",
              tagline: "A place worth seeing, three times a week: what to see, when to go and a local tip.",
              about: "From national parks to ancient cities: a destination from around the world, three times a week, with the sights, " \
                     "the best time to go, a money-saving tip and the official site to plan with." },
    events: { handle: "aroundtheworld", name: "Around the World", category: "media",
              tagline: "This week around the world: festivals, holidays, faith days, sport and sky events.",
              about: "Every Monday: what's happening around the world in the week ahead, from Lunar New Year to Carnival, national days, " \
                     "big matches and meteor showers. Every date is checked with the organiser or an official source." },
    docs: { handle: "docuclub", name: "Documentary Club", category: "media",
            tagline: "A documentary worth your evening: nature, history, science, faith and true stories.",
            about: "Every evening, a well-reviewed documentary film or series: what it's about, its rating and where to watch, with " \
                   "a question to talk about. Film data and posters from TMDB." },
    books: { handle: "bookclub", name: "Brethreign Book Club", category: "community",
             tagline: "Great books, one chapter at a time.",
             about: "We read a book together, one chapter at a time: what it says, why it matters and questions " \
                    "to talk about. A faith book and a management book." }
  }.freeze

  module_function

  def owner
    official = Page.by_handle(OfficialPage::HANDLE).first
    official&.memberships&.where(role: :owner, status: :active)&.first&.user ||
      User.where(role: :super_admin).order(:id).first
  end

  # The page for `key`, created (verified, owned by the official page's owner) if needed.
  def page(key)
    spec = SPECS.fetch(key.to_sym)
    found = Page.by_handle(spec[:handle]).first
    return found if found

    who = owner or return nil
    Page.transaction do
      page = Page.new(handle: spec[:handle], created_by: who, name: spec[:name], category: spec[:category],
                      tagline: spec[:tagline], about: spec[:about], website: "https://brethreign.com",
                      status: :active, verified_at: Time.current, verified_by: who, verification_status: :approved,
                      staff_override: true)
      page.save!
      page.memberships.create!(user: who, role: :owner, status: :active, accepted_at: Time.current)
      page
    end
  end

  # How many posts a Page may make in a day (Lagos time). One, so the Pages
  # never bury what members post; the Briefing and the Sports Roundup have a
  # morning and an evening edition. Tech Bro is not capped: his pathway stage,
  # guides and job desk cards each keep their own slot.
  DAILY_LIMITS = Hash.new(1).merge(briefing: 2, sports: 2, techbro: Float::INFINITY).freeze

  def room_today?(key, pg = page(key))
    return false unless pg

    today = Time.current.in_time_zone("Africa/Lagos").all_day
    Post.where(page: pg, created_at: today).where.not(status: :draft).count < DAILY_LIMITS[key.to_sym]
  end

  # A post on the page, written by its owner. Nothing is posted once the Page
  # has had its say for the day (room_today?).
  def post!(key, title:, html:, tags:)
    pg = page(key) or return nil
    return nil unless room_today?(key, pg)

    poster = pg.memberships.where(role: :owner, status: :active).first&.user || pg.created_by
    Post.create!(user: poster, page: pg, kind: :breath, status: :published, title: title, content: html, tag_list: tags)
  end
end
