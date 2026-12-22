# frozen_string_literal: true

require "net/http"

module Umami
  # Lecture seule de l'API Umami. Toute panne devient une Umami::Client::Error.
  class Client
    Error = Class.new(StandardError)
    AccessDenied = Class.new(Error)

    OPEN_TIMEOUT = 2
    READ_TIMEOUT = 5

    def initialize(api_key: Umami.api_key, url: ENV.fetch("UMAMI_URL", Umami::URL))
      @api_key = api_key
      @url = url
    end

    # client.get("/api/websites/<id>/stats", startAt: …) => JSON décodé
    def get(path, params = {})
      uri = URI.join(@url, path)
      uri.query = URI.encode_www_form(params)
      request = Net::HTTP::Get.new(uri, "Authorization" => "Bearer #{@api_key}", "Accept" => "application/json")
      parse(perform(uri, request))
    rescue SocketError, SystemCallError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError,
           Net::HTTPBadResponse, JSON::ParserError => e
      raise Error, "#{e.class}: #{e.message}"
    end

    private

    def perform(uri, request)
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                          open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) { |http| http.request(request) }
    end

    def parse(response)
      case response.code.to_i
      when 200 then JSON.parse(response.body)
      when 401, 403 then raise AccessDenied, "Umami answered #{response.code}"
      else raise Error, "Umami answered #{response.code}"
      end
    end
  end
end
