# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# The posting API downloads images from links people send it. None of these
# tests touch the network: DNS answers and HTTP responses are stubbed.
class RemoteImageFetcherTest < ActiveSupport::TestCase
  PNG = Rails.root.join("public/icon.png").binread

  def with_dns(table, &block)
    RemoteImageFetcher.stub(:resolve, ->(host) { Array(table.fetch(host, [])) }, &block)
  end

  def refused(url)
    assert_raises(RemoteImageFetcher::Error) { RemoteImageFetcher.fetch(url) }.message
  end

  # A fetcher whose HTTP calls answer from `responses` (keyed by host), after
  # the real address check has run.
  def fetcher_answering(responses)
    fetcher = RemoteImageFetcher.new
    fetcher.define_singleton_method(:get) do |uri|
      send(:safe_address, uri.host)
      responses.fetch(uri.host).call
    end
    fetcher
  end

  def redirect_to(location)
    -> { Net::HTTPFound.new("1.1", "302", "Found").tap { |res| res["location"] = location } }
  end

  def ok(body, type)
    lambda do
      response = Net::HTTPOK.new("1.1", "200", "OK")
      response["content-type"] = type
      [ response, body ]
    end
  end

  test "only https links are accepted" do
    assert_match(/https/, refused("http://example.com/a.png"))
    assert_match(/https/, refused("ftp://example.com/a.png"))
    assert_match(/https/, refused("file:///etc/passwd"))
    assert_match(/valid link/, refused("not a url"))
  end

  test "links with a username or password are refused" do
    assert_match(/username/, refused("https://user:pass@example.com/a.png"))
  end

  test "hosts that point inside a network are refused" do
    {
      "loopback.test" => "127.0.0.1",
      "private10.test" => "10.1.2.3",
      "private172.test" => "172.20.0.5",
      "private192.test" => "192.168.1.1",
      "metadata.test" => "169.254.169.254",
      "cgnat.test" => "100.64.0.1",
      "zero.test" => "0.0.0.0",
      "v6loop.test" => "::1",
      "v6ula.test" => "fd00::1",
      "v6link.test" => "fe80::1",
      "mapped.test" => "::ffff:127.0.0.1"
    }.each do |host, ip|
      with_dns(host => [ ip ]) do
        assert_match(/private network/, refused("https://#{host}/a.png"), "#{host} (#{ip}) should be refused")
      end
    end
  end

  test "a host with any internal address is refused, even alongside a public one" do
    with_dns("mixed.test" => [ "93.184.216.34", "10.0.0.1" ]) do
      assert_match(/private network/, refused("https://mixed.test/a.png"))
    end
  end

  test "a literal internal IP in the link is refused" do
    with_dns("127.0.0.1" => [ "127.0.0.1" ], "169.254.169.254" => [ "169.254.169.254" ]) do
      assert_match(/private network/, refused("https://127.0.0.1/a.png"))
      assert_match(/private network/, refused("https://169.254.169.254/latest/meta-data"))
    end
  end

  test "a host that doesn't resolve is refused" do
    with_dns({}) { assert_match(/couldn't be found/, refused("https://nowhere.test/a.png")) }
  end

  test "the connection is pinned to the checked address" do
    with_dns("cdn.test" => [ "93.184.216.34" ]) do
      http = Net::HTTP.new("cdn.test", 443)
      Net::HTTP.stub(:new, http) do
        http.stub(:start, ->(*) { raise SocketError }) do
          assert_raises(RemoteImageFetcher::Error) { RemoteImageFetcher.fetch("https://cdn.test/a.png") }
        end
      end
      assert_equal "93.184.216.34", http.ipaddr
      assert http.use_ssl?
      assert_equal RemoteImageFetcher::READ_TIMEOUT, http.read_timeout
    end
  end

  test "redirects are checked again, so one can't lead inside the network" do
    with_dns("cdn.test" => [ "93.184.216.34" ], "inside.test" => [ "10.0.0.7" ]) do
      fetcher = fetcher_answering("cdn.test" => redirect_to("https://inside.test/secret.png"))
      error = assert_raises(RemoteImageFetcher::Error) { fetcher.fetch("https://cdn.test/a.png") }
      assert_match(/private network/, error.message)
    end
  end

  test "a redirect to plain http is refused" do
    with_dns("cdn.test" => [ "93.184.216.34" ]) do
      fetcher = fetcher_answering("cdn.test" => redirect_to("http://cdn.test/a.png"))
      assert_match(/https/, assert_raises(RemoteImageFetcher::Error) { fetcher.fetch("https://cdn.test/a.png") }.message)
    end
  end

  test "at most 3 redirects are followed" do
    with_dns("loop.test" => [ "93.184.216.34" ]) do
      fetcher = fetcher_answering("loop.test" => redirect_to("https://loop.test/again.png"))
      assert_match(/too many redirects/, assert_raises(RemoteImageFetcher::Error) { fetcher.fetch("https://loop.test/a.png") }.message)
    end
  end

  test "a redirect to a public image is followed and the image returned" do
    with_dns("cdn.test" => [ "93.184.216.34" ], "img.test" => [ "151.101.1.1" ]) do
      fetcher = fetcher_answering("cdn.test" => redirect_to("https://img.test/flyer.png"), "img.test" => ok(PNG, "image/png"))
      result = fetcher.fetch("https://cdn.test/go")

      assert_equal "image/png", result.content_type
      assert_equal "flyer.png", result.filename
      assert_equal PNG.bytesize, result.io.read.bytesize
    end
  end

  test "something that isn't an image is refused, whatever the server calls it" do
    with_dns("cdn.test" => [ "93.184.216.34" ]) do
      html = "<html><body>hi</body></html>"
      assert_match(/isn't a JPEG/, assert_raises(RemoteImageFetcher::Error) { fetcher_answering("cdn.test" => ok(html, "image/png")).fetch("https://cdn.test/a.png") }.message)
      assert_match(/isn't a JPEG/, assert_raises(RemoteImageFetcher::Error) { fetcher_answering("cdn.test" => ok(PNG, "text/html")).fetch("https://cdn.test/a.png") }.message)
      assert_match(/empty/, assert_raises(RemoteImageFetcher::Error) { fetcher_answering("cdn.test" => ok("", "image/png")).fetch("https://cdn.test/a.png") }.message)
    end
  end

  test "an error status is reported" do
    with_dns("cdn.test" => [ "93.184.216.34" ]) do
      fetcher = fetcher_answering("cdn.test" => -> { [ Net::HTTPNotFound.new("1.1", "404", "Not Found"), "" ] })
      assert_match(/404/, assert_raises(RemoteImageFetcher::Error) { fetcher.fetch("https://cdn.test/a.png") }.message)
    end
  end

  test "a download that runs past the overall time limit is stopped" do
    fetcher = RemoteImageFetcher.new
    with_dns("cdn.example.com" => "93.184.216.34") do
      fetcher.stub(:past_deadline?, true) do
        error = assert_raises(RemoteImageFetcher::Error) { fetcher.fetch("https://cdn.example.com/a.png") }
        assert_match(/too long/, error.message)
      end
    end
  end
end
