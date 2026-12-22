# frozen_string_literal: true

require "ipaddr"
require "resolv"

# Downloads an image someone points the posting API at (a GoHighLevel media
# link, a CDN URL), safely:
# - https only;
# - the host is looked up first and refused if it points inside a network
#   (private, loopback, link-local, carrier-grade NAT...), and the connection
#   is made to that checked address, so DNS can't be swapped in between;
# - at most 3 redirects, each checked the same way;
# - 10 MB at most, read in pieces and cut off past the limit;
# - only JPEG, PNG, WebP and GIF, by both the server's word and the bytes;
# - short timeouts, and 20 seconds for the whole download, so a server that
#   drips bytes can't hold the request open.
class RemoteImageFetcher
  class Error < StandardError; end

  MAX_BYTES = 10.megabytes
  MAX_REDIRECTS = 3
  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 10
  TOTAL_TIMEOUT = 20 # seconds for the whole download, redirects included
  TYPES = {
    "image/jpeg" => "jpg", "image/png" => "png", "image/webp" => "webp", "image/gif" => "gif"
  }.freeze
  BLOCKED_RANGES = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24
    192.0.2.0/24 192.168.0.0/16 198.18.0.0/15 198.51.100.0/24 203.0.113.0/24 224.0.0.0/4 240.0.0.0/4
    ::/128 ::1/128 ::ffff:0:0/96 64:ff9b::/96 fc00::/7 fe80::/10 ff00::/8
  ].map { |range| IPAddr.new(range) }.freeze

  Result = Struct.new(:io, :filename, :content_type, keyword_init: true)

  # The addresses a host name points to (swapped out in tests).
  def self.resolve(host) = Resolv.getaddresses(host)

  def self.fetch(url) = new.fetch(url)

  def fetch(url)
    @deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + TOTAL_TIMEOUT
    uri = parse(url)
    (MAX_REDIRECTS + 1).times do
      response, body = get(uri)
      case response
      when Net::HTTPRedirection
        uri = parse(URI.join(uri.to_s, response["location"].to_s).to_s)
      when Net::HTTPSuccess
        return build_result(uri, response, body)
      else
        raise Error, "#{uri.host} answered #{response.code}"
      end
    end
    raise Error, "too many redirects"
  end

  private

  def parse(url)
    uri = URI.parse(url.to_s.strip)
    raise Error, "must be an https:// link" unless uri.is_a?(URI::HTTPS) && uri.host.present?
    raise Error, "can't include a username or password" if uri.userinfo

    uri
  rescue URI::InvalidURIError
    raise Error, "isn't a valid link"
  end

  # The first public address for the host; refuses if any address is internal.
  def safe_address(host)
    addresses = self.class.resolve(host)
    raise Error, "#{host} couldn't be found" if addresses.empty?

    ips = addresses.map { |a| IPAddr.new(a) }
    raise Error, "points to a private network" if ips.any? { |ip| internal?(ip) }

    ips.first.to_s
  rescue IPAddr::InvalidAddressError
    raise Error, "#{host} couldn't be found"
  end

  def internal?(ip)
    BLOCKED_RANGES.any? { |range| range.family == ip.family && range.include?(ip) }
  end

  def past_deadline?
    @deadline && Process.clock_gettime(Process::CLOCK_MONOTONIC) > @deadline
  end

  def get(uri)
    raise Error, "took too long to download" if past_deadline?

    http = Net::HTTP.new(uri.host, uri.port)
    http.ipaddr = safe_address(uri.host)
    http.use_ssl = true
    http.open_timeout = OPEN_TIMEOUT
    http.read_timeout = READ_TIMEOUT
    http.write_timeout = OPEN_TIMEOUT
    http.ssl_timeout = OPEN_TIMEOUT

    body = +""
    response = nil
    http.start do |connection|
      request = Net::HTTP::Get.new(uri)
      request["User-Agent"] = "Brethreign/1.0 (+https://brethreign.com/developers)"
      request["Accept"] = TYPES.keys.join(", ")
      connection.request(request) do |res|
        response = res
        next unless res.is_a?(Net::HTTPSuccess)

        if res["content-length"].to_i > MAX_BYTES
          raise Error, "is larger than #{MAX_BYTES / 1.megabyte} MB"
        end

        res.read_body do |chunk|
          raise Error, "took too long to download" if past_deadline?
          body << chunk
          raise Error, "is larger than #{MAX_BYTES / 1.megabyte} MB" if body.bytesize > MAX_BYTES
        end
      end
    end
    [ response, body ]
  rescue Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout
    raise Error, "took too long to download"
  rescue OpenSSL::SSL::SSLError, SocketError, SystemCallError, IOError
    raise Error, "couldn't be downloaded"
  end

  def build_result(uri, response, body)
    raise Error, "is empty" if body.empty?

    declared = response.content_type.to_s.downcase
    sniffed = Marcel::MimeType.for(StringIO.new(body))
    type = TYPES.key?(sniffed) ? sniffed : nil
    raise Error, "isn't a JPEG, PNG, WebP or GIF image" unless type && (declared.blank? || declared.start_with?("image/") || declared == "application/octet-stream")

    name = File.basename(uri.path.to_s).sub(/\.[^.]*\z/, "").gsub(/[^\w-]/, "").first(40).presence || "image"
    Result.new(io: StringIO.new(body), filename: "#{name}.#{TYPES[type]}", content_type: type)
  end
end
