# frozen_string_literal: true

require "net/http"

module Intake
  # Asks the local Ollama server to read one image. The address is fixed on purpose: the forms hold personal
  # data and must not leave this computer.
  class OllamaClient
    Error = Class.new(StandardError)
    # Nobody answers: no point in trying the next form.
    Unavailable = Class.new(Error)

    HOST = "localhost"
    PORT = 11_434
    DEFAULT_MODEL = "qwen3-vl:8b-instruct"
    OPEN_TIMEOUT = 5
    # Without a graphics card, one form can take several minutes.
    READ_TIMEOUT = 600
    # num_predict stops a model that repeats itself for ever.
    OPTIONS = { temperature: 0, num_ctx: 8192, num_predict: 1500 }.freeze

    attr_reader :model

    def initialize(model: ENV.fetch("INTAKE_MODEL", DEFAULT_MODEL))
      @model = model
    end

    # => the Hash described by `schema` (JSON schema).
    def read_image(image, prompt:, schema:)
      body = { model:, stream: false, format: schema, options: OPTIONS,
               messages: [ { role: "user", content: prompt, images: [ Base64.strict_encode64(image) ] } ] }
      parse(post("/api/chat", body))
    rescue Errno::ECONNREFUSED, Net::OpenTimeout, SocketError => e
      raise Unavailable, "Ollama does not answer on #{HOST}:#{PORT} (#{e.class})"
    rescue SystemCallError, IOError, Timeout::Error, Net::ProtocolError, Net::HTTPBadResponse => e
      raise Error, "#{e.class}: #{e.message}"
    end

    private

    def post(path, body)
      request = Net::HTTP::Post.new(path, "Content-Type" => "application/json")
      request.body = body.to_json
      # nil: never through a proxy set in the environment.
      http = Net::HTTP.new(HOST, PORT, nil)
      http.open_timeout = OPEN_TIMEOUT
      http.read_timeout = READ_TIMEOUT
      http.start { |connection| connection.request(request) }
    end

    # The answer itself is never put in an error message: it holds what is written on the form.
    def parse(response)
      raise Unavailable, "Ollama does not have the model #{model}: ollama pull #{model}" if response.code.to_i == 404
      raise Error, "Ollama answered #{response.code}" unless response.code.to_i == 200

      answer = JSON.parse(JSON.parse(response.body).dig("message", "content").to_s)
      raise Error, "the model did not answer with an object" unless answer.is_a?(Hash)

      answer
    rescue JSON::ParserError
      raise Error, "the model did not answer with complete JSON"
    end
  end
end
