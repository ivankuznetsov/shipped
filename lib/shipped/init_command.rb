# frozen_string_literal: true

require "shipped/config"
require "shipped/repo"

module Shipped
  class InitCommand
    DEFAULT_CRON = "0 9 * * *"
    MAX_CHAT_ID_ATTEMPTS = 3

    def initialize(stdin: $stdin, stdout: $stdout, stderr: $stderr)
      @stdin = stdin
      @stdout = stdout
      @stderr = stderr
    end

    def run
      repo = Repo.detect
      fail!("shipped: config already exists at #{Config.path}; aborting.") if File.exist?(Config.path)

      token = prompt_token
      chat_ids = prompt_chat_ids

      Config.write(
        repo: repo,
        telegram: {
          bot_token: token,
          chat_ids: chat_ids
        },
        schedule: { cron: DEFAULT_CRON }
      )

      @stdout.puts "shipped: wrote #{Config.path}"
      0
    end

    private

    def prompt_token
      @stdout.print "Telegram bot token: "
      token = @stdin.gets&.strip
      fail!("shipped: telegram bot token cannot be empty") if token.nil? || token.empty?

      token
    end

    def prompt_chat_ids
      hint = ""
      MAX_CHAT_ID_ATTEMPTS.times do
        @stdout.print "Telegram chat ids (comma-separated integers)#{hint}: "
        return parse_chat_ids(@stdin.gets)
      rescue ArgumentError
        @stderr.puts "shipped: chat ids must be comma-separated integers"
        hint = " (e.g. 123, -456)"
      end

      fail!("shipped: chat ids must be comma-separated integers")
    end

    def parse_chat_ids(line)
      parts = line.to_s.split(",").map(&:strip)
      raise ArgumentError if parts.empty? || parts.any?(&:empty?)

      parts.map { |part| Integer(part, 10) }
    end

    def fail!(message)
      @stderr.puts message
      raise SystemExit, 1
    end
  end
end
