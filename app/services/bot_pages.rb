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

  # A post on the page, written by its owner.
  def post!(key, title:, html:, tags:)
    pg = page(key) or return nil
    poster = pg.memberships.where(role: :owner, status: :active).first&.user || pg.created_by
    Post.create!(user: poster, page: pg, kind: :breath, status: :published, title: title, content: html, tag_list: tags)
  end
end
