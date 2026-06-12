# frozen_string_literal: true

require "fileutils"
require "tomlrb"

module Shipped
  module Config
    ConfigData = Struct.new(:repo, :bot_token, :chat_ids, :cron, :git_repos)

    module_function

    def path
      ENV["SHIPPED_CONFIG"] || File.expand_path("~/.config/shipped/config.toml")
    end

    def load
      config_path = path
      abort "shipped: config not found at #{config_path}. Run 'shipped init' first." unless File.exist?(config_path)

      data = Tomlrb.load_file(config_path)
      telegram = nested_table(data, "telegram")
      schedule = nested_table(data, "schedule")
      git = optional_nested_table(data, "git")
      ConfigData.new(
        validate_repo(data["repo"]),
        validate_bot_token(telegram["bot_token"]),
        validate_chat_ids(telegram["chat_ids"]),
        validate_cron(schedule["cron"]),
        validate_git_repos(git&.fetch("repos", nil))
      ).freeze
    rescue Tomlrb::ParseError, SystemCallError, IOError => e
      abort "shipped: config error: #{e.message}"
    end

    def write(hash)
      config_path = path
      FileUtils.mkdir_p(File.dirname(config_path))
      File.write(config_path, serialize(hash))
      File.chmod(0o600, config_path)
    end

    def serialize(hash)
      repo = hash.fetch(:repo)
      telegram = hash.fetch(:telegram)
      schedule = hash.fetch(:schedule)

      <<~TOML
        repo = "#{toml_string(repo)}"

        [telegram]
        bot_token = "#{toml_string(telegram.fetch(:bot_token))}"
        chat_ids = [#{telegram.fetch(:chat_ids).join(", ")}]

        [schedule]
        cron = "#{toml_string(schedule.fetch(:cron))}"
      TOML
    end
    private_class_method :serialize

    def toml_string(value)
      value.to_s.gsub("\\", "\\\\\\").gsub("\"", "\\\"")
    end
    private_class_method :toml_string

    def nested_table(data, key)
      value = data[key]
      abort "shipped: config error: missing [#{key}] section" if value.nil?
      return value if value.is_a?(Hash)

      abort "shipped: config error: #{key} must be a table"
    end
    private_class_method :nested_table

    def optional_nested_table(data, key)
      value = data[key]
      return nil if value.nil?
      return value if value.is_a?(Hash)

      abort "shipped: config error: #{key} must be a table"
    end
    private_class_method :optional_nested_table

    def validate_repo(value)
      return value if value.is_a?(String) && value.match?(%r{\A[^/\s]+/[^/\s]+\z})

      abort "shipped: config error: repo must be owner/name"
    end
    private_class_method :validate_repo

    def validate_bot_token(value)
      return value if value.is_a?(String) && !value.empty?

      abort "shipped: config error: telegram.bot_token must be a non-empty string"
    end
    private_class_method :validate_bot_token

    def validate_chat_ids(value)
      if value.is_a?(Array) && !value.empty? && value.all? { |chat_id| chat_id.is_a?(Integer) }
        return value
      end

      abort "shipped: config error: telegram.chat_ids must be a non-empty array of integers"
    end
    private_class_method :validate_chat_ids

    def validate_cron(value)
      return value if value.is_a?(String) && !value.empty?

      abort "shipped: config error: schedule.cron must be a non-empty string"
    end
    private_class_method :validate_cron

    def validate_git_repos(value)
      return [] if value.nil?
      return value if value.is_a?(Array) && value.all? { |repo| repo.is_a?(String) && !repo.empty? }

      abort "shipped: config error: git.repos must be an array of non-empty strings"
    end
    private_class_method :validate_git_repos
  end
end
