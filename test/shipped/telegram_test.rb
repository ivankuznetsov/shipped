# frozen_string_literal: true

require "uri"

require "test_helper"
require "shipped/telegram"

module Shipped
  class TelegramTest < Minitest::Test
    Response = Struct.new(:code, :body)

    def test_successful_send_posts_expected_form_body
      http = FakeHTTP.new(Response.new("200", '{"ok":true}'))
      client = Telegram.new(token: "token", http: http)

      client.send_message(chat_id: 123, text: "hello")

      assert_equal [["api.telegram.org", 443, { use_ssl: true, open_timeout: 10, read_timeout: 30 }]], http.starts

      request = http.requests.fetch(0)
      assert_equal "POST", request.method
      assert_equal "/bottoken/sendMessage", request.path

      form = URI.decode_www_form(request.body).to_h
      assert_equal "123", form["chat_id"]
      assert_equal "hello", form["text"]
      assert_equal "MarkdownV2", form["parse_mode"]
      assert_equal "true", form["disable_web_page_preview"]
    end

    def test_telegram_error_raises_with_description
      http = FakeHTTP.new(Response.new("400", '{"ok":false,"description":"chat not found"}'))
      error = assert_raises(Telegram::Error) do
        Telegram.new(token: "token", http: http).send_message(chat_id: 123, text: "hello")
      end

      assert_equal 123, error.chat_id
      assert_equal 400, error.status
      assert_equal "chat not found", error.description
      assert_includes error.message, "chat not found"
    end

    def test_http_500_raises_with_status
      http = FakeHTTP.new(Response.new("500", "server error"))
      error = assert_raises(Telegram::Error) do
        Telegram.new(token: "token", http: http).send_message(chat_id: 123, text: "hello")
      end

      assert_equal 500, error.status
      assert_includes error.message, "HTTP 500"
    end

    def test_network_timeout_is_wrapped
      http = FakeHTTP.new(nil, Timeout::Error.new("execution expired"))
      error = assert_raises(Telegram::Error) do
        Telegram.new(token: "token", http: http).send_message(chat_id: 123, text: "hello")
      end

      assert_equal 123, error.chat_id
      assert_nil error.status
      assert_includes error.message, "execution expired"
    end

    class FakeHTTP
      attr_reader :requests, :starts

      def initialize(response, error = nil)
        @response = response
        @error = error
        @requests = []
        @starts = []
      end

      def start(host, port, **options)
        @starts << [host, port, options]
        raise @error if @error

        yield self
      end

      def request(request)
        @requests << request
        @response
      end
    end
  end
end
