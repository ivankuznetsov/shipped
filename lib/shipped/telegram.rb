# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "timeout"
require "uri"

module Shipped
  class Telegram
    class Error < StandardError
      attr_reader :chat_id, :status, :description

      def initialize(chat_id:, status:, description:)
        @chat_id = chat_id
        @status = status
        @description = description

        message = +"chat=#{chat_id}"
        message << " status=#{status}" if status
        message << " #{description}" if description && !description.empty?
        super(message)
      end
    end

    def initialize(token:, http: Net::HTTP)
      @token = token
      @http = http
    end

    def send_message(chat_id:, text:)
      uri = URI("https://api.telegram.org/bot#{@token}/sendMessage")
      request = Net::HTTP::Post.new(uri)
      request.set_form_data(
        "chat_id" => chat_id,
        "text" => text,
        "parse_mode" => "MarkdownV2",
        "disable_web_page_preview" => "true"
      )

      response = @http.start(
        uri.host,
        uri.port,
        use_ssl: true,
        open_timeout: 10,
        read_timeout: 30
      ) do |connection|
        connection.request(request)
      end

      status = response.code.to_i
      payload = parse_response(response.body)
      return if status.between?(200, 299) && payload["ok"] == true

      raise Error.new(
        chat_id: chat_id,
        status: status,
        description: payload["description"] || "HTTP #{status}"
      )
    rescue Error
      raise
    rescue Timeout::Error,
           SocketError,
           SystemCallError,
           IOError,
           OpenSSL::SSL::SSLError,
           Net::ProtocolError => e
      raise Error.new(chat_id: chat_id, status: nil, description: e.message)
    end

    private

    def parse_response(body)
      JSON.parse(body.to_s)
    rescue JSON::ParserError
      {}
    end
  end
end
