# frozen_string_literal: true

require "date"

require "shipped/config"
require "shipped/digest"
require "shipped/github"
require "shipped/telegram"

module Shipped
  class SendCommand
    def initialize(now: Time.now, stderr: $stderr, stdout: $stdout, dry_run: false)
      @now = now
      @stderr = stderr
      @stdout = stdout
      @dry_run = dry_run
    end

    def run
      cfg = Config.load
      window_end = @now
      window_start = window_end - 86_400
      prs = Github.merged_prs(repo: cfg.repo, window_start: window_start, window_end: window_end)
      return 0 if prs.empty?

      text = Digest.build(prs: prs, date: @now.to_date)
      return dry_run(text) if @dry_run

      client = Telegram.new(token: cfg.bot_token)
      failures = send_to_chats(client, cfg.chat_ids, text)
      failures.empty? ? 0 : 1
    end

    private

    def dry_run(text)
      @stdout.puts text
      0
    end

    def send_to_chats(client, chat_ids, text)
      failures = []
      chat_ids.each do |chat_id|
        client.send_message(chat_id: chat_id, text: text)
      rescue Telegram::Error => e
        @stderr.puts "shipped: telegram error for chat=#{chat_id}: #{e.message}"
        failures << e
      end
      failures
    end
  end
end
