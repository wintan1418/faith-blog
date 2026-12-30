require "test_helper"
require "capybara/selenium/driver"

# Capybara (3.40) clears storage between tests with
# Storage.clearDataForOrigin(origin: "*"), which Chrome 158 rejects
# ("* is not a valid URL"), failing every system test. Clear the test
# server's origin instead, and cookies through the Network domain.
module ChromeResetForCurrentChrome
  mattr_accessor :origin

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies") if params[:storageTypes].to_s.include?("cookies")
    super(cmd, params.merge(origin: ChromeResetForCurrentChrome.origin)) if ChromeResetForCurrentChrome.origin
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeResetForCurrentChrome)

# Warden's login_as signs in whichever request reaches the app next. In a
# browser that is not always the page: a service worker's own fetches, or a
# background fetch from the page still open, could take it, and the page then
# opened signed out (the sign-in screen instead of the chat). System tests sign
# in on the next page load instead: the first request that is a document.
module SignInOnNextPage
  mattr_accessor :pending

  Warden::Manager.on_request do |proxy|
    next unless (user, opts = SignInOnNextPage.pending)

    dest = proxy.env["HTTP_SEC_FETCH_DEST"]
    next unless dest.nil? || %w[document iframe].include?(dest)

    SignInOnNextPage.pending = nil
    proxy.set_user(user, opts)
  end

  def login_as(user, opts = {})
    SignInOnNextPage.pending = [ user, { event: :authentication }.merge(opts) ]
  end
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  include Warden::Test::Helpers
  prepend SignInOnNextPage
  teardown { SignInOnNextPage.pending = nil }
  # Every driven_by needs its own driver name: Capybara keeps one browser per
  # name, so classes sharing :selenium got whichever browser (user agent,
  # screen size) was set up first. In CI's random order that ran the desktop
  # split inbox (1280px) in a 390px phone browser left by a phone test, where
  # the chat list is hidden. A class that gives no name gets one of its own.
  def self.driven_by(driver, options: {}, **rest, &capabilities)
    options = { name: :"#{name.underscore.tr("/", "_")}_browser" }.merge(options)
    super(driver, options: options, **rest, &capabilities)
  end

  # (A CI runner has no mouse: Chrome reports `hover: none` there, and tests
  # with hover-only steps check matchMedia first. Faking a mouse with
  # blink-settings made matchMedia say "hover" while real hovering still
  # failed, so it was removed.)
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ], options: { name: :desktop_chrome }

  # Capybara's 2s default is shorter than one chat switch on a busy machine:
  # Up/Down in the split inbox fetches the next chat while the list's own
  # refresh and the service worker's requests share the server, and the
  # switch landed after assert_current_path had given up. Matchers return as
  # soon as they match, so a longer ceiling only costs time when a test fails.
  Capybara.default_max_wait_time = 5

  # A service worker registered by an earlier test stays in the browser and,
  # on the next visit, fetches /service-worker.js, /feed and /offline itself.
  # Those requests can take Warden's one-shot login_as, so the page under test
  # ends up signed out. Start each test without one.
  # A brand-new member's first feed opens the topic picker over everything.
  setup { FeedController.offer_interests_enabled = false }
  teardown { FeedController.offer_interests_enabled = true }

  setup do
    server = Capybara.current_session.server
    ChromeResetForCurrentChrome.origin = "http://#{server.host}:#{server.port}"
    if page.driver.respond_to?(:browser) && page.driver.browser.respond_to?(:execute_cdp)
      page.driver.browser.execute_cdp("Storage.clearDataForOrigin",
                                      origin: ChromeResetForCurrentChrome.origin,
                                      storageTypes: "service_workers,cache_storage")
    end
    reset_device_emulation
    browser_time_zone(BibleHabit::DEFAULT_ZONE)
  end

  # Tests that check phone widths call Emulation.setDeviceMetricsOverride (and
  # Word Hunt turns on touch emulation) on the shared desktop browser. Those
  # settings outlive the test, so in CI's random order the next "desktop" test
  # ran at 390px with touch: the left rail and the header Give button were
  # hidden, and hover/long-press tests behaved like a phone. Every test starts
  # at its driver's real size, with a mouse.
  def reset_device_emulation
    return unless page.driver.respond_to?(:browser) && page.driver.browser.respond_to?(:execute_cdp)

    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  # The browser's own time zone. Pages send it to the server (the Daily Bible
  # stores it as the member's zone and counts "today" in it), so leaving it to
  # the machine made tests depend on where they ran: a UTC CI runner moved the
  # member from Lagos to UTC mid-test, and between 23:00 and 00:00 UTC that
  # turned Lagos "yesterday" into "today". Every test starts in the app's
  # default member zone, Africa/Lagos, wherever it runs.
  def browser_time_zone(name)
    return unless page.driver.respond_to?(:browser) && page.driver.browser.respond_to?(:execute_cdp)

    page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: name)
  rescue Selenium::WebDriver::Error::WebDriverError => e
    # Chrome refuses to set the zone it already has; anything else is real.
    raise unless e.message.include?("already in effect")
  end

  # The Brethreign splash covers the page for at least 400ms after each full
  # load; a press made under it lands on the splash, not the page. Wait until
  # it lets taps through (it gets .is-leaving and pointer-events: none).
  # The Christmas splash stays 1.4s, and a busy CI machine runs its timers
  # late: allow 10s, it is a readiness wait, not a speed check.
  def visit(...)
    super
    assert_no_selector "#fc-splash:not(.is-leaving)", visible: :all, wait: 10
  end

  # Hover can land before the page is ready on a slow CI machine: move away
  # and hover again until what it reveals is visible.
  def hover_until(target, revealed, tries: 4)
    tries.times do
      find(target).hover
      return find(revealed, visible: true, wait: 2)
    rescue Capybara::ElementNotFound
      find("body").hover
    end
    find(revealed, visible: true)
  end
end
