# frozen_string_literal: true

require "stringio"
require "time"

require "test_helper"
require "shipped/config"
require "shipped/github"
require "shipped/send_command"

module Shipped
  class SendCommandTest < Minitest::Test
    PullRequest = Struct.new(:title, :number, :author, :url, :merged_at)
    ConfigRecord = Struct.new(:repo, :bot_token, :chat_ids, :cron)

    def setup
      @now = Time.iso8601("2026-05-26T09:00:00Z")
      @config = ConfigRecord.new("owner/name", "token", [123, 456], "0 9 * * *")
    end

    def test_zero_prs_exits_zero_without_telegram_or_logs
      telegram_instantiated = false
      stderr = StringIO.new

      with_config_and_prs([]) do
        Telegram.stub(:new, ->(**) { telegram_instantiated = true }) do
          result = SendCommand.new(now: @now, stderr: stderr).run

          assert_equal 0, result
        end
      end

      refute telegram_instantiated
      assert_empty stderr.string
    end

    def test_sends_digest_to_each_chat
      client = FakeTelegram.new

      with_config_and_prs(three_prs) do
        Telegram.stub(:new, ->(token:) {
          assert_equal "token", token
          client
        }) do
          result = SendCommand.new(now: @now, stderr: StringIO.new).run

          assert_equal 0, result
        end
      end

      assert_equal [123, 456], client.sent.map(&:first)
      assert client.sent.all? { |_, text| text.include?("PR 1") && text.include?("PR 2") && text.include?("PR 3") }
    end

    def test_telegram_failure_returns_one_but_attempts_all_chats
      client = FakeTelegram.new(123 => Telegram::Error.new(chat_id: 123, status: 400, description: "chat not found"))
      stderr = StringIO.new

      with_config_and_prs(three_prs) do
        Telegram.stub(:new, client) do
          result = SendCommand.new(now: @now, stderr: stderr).run

          assert_equal 1, result
        end
      end

      assert_equal [123, 456], client.sent.map(&:first)
      assert_includes stderr.string, "shipped: telegram error for chat=123"
      assert_includes stderr.string, "chat not found"
    end

    def test_network_error_on_all_chats_logs_one_line_per_chat
      client = FakeTelegram.new(
        123 => Telegram::Error.new(chat_id: 123, status: nil, description: "timeout"),
        456 => Telegram::Error.new(chat_id: 456, status: nil, description: "timeout")
      )
      stderr = StringIO.new

      with_config_and_prs(three_prs) do
        Telegram.stub(:new, client) do
          result = SendCommand.new(now: @now, stderr: stderr).run

          assert_equal 1, result
        end
      end

      assert_equal 2, stderr.string.lines.size
      assert_includes stderr.string, "chat=123"
      assert_includes stderr.string, "chat=456"
    end

    def test_dry_run_prints_digest_without_posting
      telegram_instantiated = false
      stdout = StringIO.new

      with_config_and_prs(three_prs) do
        Telegram.stub(:new, ->(**) { telegram_instantiated = true }) do
          result = SendCommand.new(now: @now, stdout: stdout, stderr: StringIO.new, dry_run: true).run

          assert_equal 0, result
        end
      end

      refute telegram_instantiated
      assert_includes stdout.string, "*Shipped on 2026\\-05\\-26*"
      assert_includes stdout.string, "PR 1"
      assert_includes stdout.string, "PR 2"
      assert_includes stdout.string, "PR 3"
    end

    private

    def with_config_and_prs(prs)
      Config.stub(:load, @config) do
        Github.stub(:merged_prs, lambda { |repo:, window_start:, window_end:|
          assert_equal "owner/name", repo
          assert_equal @now - 86_400, window_start
          assert_equal @now, window_end
          prs
        }) do
          yield
        end
      end
    end

    def three_prs
      [
        pr(title: "PR 1", number: 1),
        pr(title: "PR 2", number: 2),
        pr(title: "PR 3", number: 3)
      ]
    end

    def pr(title:, number:)
      PullRequest.new(
        title,
        number,
        "alice",
        "https://github.com/owner/name/pull/#{number}",
        @now
      )
    end

    class FakeTelegram
      attr_reader :sent

      def initialize(failures = {})
        @failures = failures
        @sent = []
      end

      def send_message(chat_id:, text:)
        @sent << [chat_id, text]
        raise @failures[chat_id] if @failures.key?(chat_id)
      end
    end
  end
end
