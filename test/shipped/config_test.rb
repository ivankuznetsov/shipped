# frozen_string_literal: true

require "test_helper"
require "shipped/config"

module Shipped
  class ConfigTest < Minitest::Test
    def test_loads_valid_config
      with_config <<~TOML do
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123, -456]

        [schedule]
        cron = "0 9 * * *"
      TOML
        config = Config.load

        assert_equal "owner/name", config.repo
        assert_equal "token", config.bot_token
        assert_equal [123, -456], config.chat_ids
        assert_equal "0 9 * * *", config.cron
        assert_equal [], config.git_repos
        assert_predicate config, :frozen?
      end
    end

    def test_loads_git_repos_when_configured
      with_config <<~TOML do
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"

        [git]
        repos = ["~/Dev/foo", "/abs/bar"]
      TOML
        config = Config.load

        assert_equal ["~/Dev/foo", "/abs/bar"], config.git_repos
        assert_predicate config, :frozen?
      end
    end

    def test_git_table_without_repos_loads_empty_list
      with_config <<~TOML do
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"

        [git]
      TOML
        assert_equal [], Config.load.git_repos
      end
    end

    def test_empty_git_repos_list_is_valid
      with_config <<~TOML do
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"

        [git]
        repos = []
      TOML
        assert_equal [], Config.load.git_repos
      end
    end

    def test_missing_file_aborts_with_helpful_message
      Dir.mktmpdir do |dir|
        with_config_path File.join(dir, "missing.toml") do
          stderr = capture_abort { Config.load }

          assert_includes stderr, "shipped: config not found"
          assert_includes stderr, "Run 'shipped init' first"
        end
      end
    end

    def test_bad_repo_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "not-a-github-repo"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"
      TOML

      assert_includes stderr, "repo"
    end

    def test_empty_bot_token_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [telegram]
        bot_token = ""
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"
      TOML

      assert_includes stderr, "telegram.bot_token"
    end

    def test_empty_chat_ids_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = []

        [schedule]
        cron = "0 9 * * *"
      TOML

      assert_includes stderr, "telegram.chat_ids"
    end

    def test_non_integer_chat_id_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123, "abc"]

        [schedule]
        cron = "0 9 * * *"
      TOML

      assert_includes stderr, "telegram.chat_ids"
    end

    def test_missing_cron_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
      TOML

      assert_includes stderr, "schedule.cron"
    end

    def test_malformed_nested_table_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"
        telegram = "not-a-table"

        [schedule]
        cron = "0 9 * * *"
      TOML

      assert_includes stderr, "telegram"
      assert_includes stderr, "must be a table"
    end

    def test_malformed_git_table_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"
        git = "not-a-table"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"
      TOML

      assert_includes stderr, "git"
      assert_includes stderr, "must be a table"
    end

    def test_non_array_git_repos_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"

        [git]
        repos = "~/Dev/foo"
      TOML

      assert_includes stderr, "git.repos"
    end

    def test_empty_string_git_repo_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"

        [git]
        repos = ["ok", ""]
      TOML

      assert_includes stderr, "git.repos"
    end

    def test_non_string_git_repo_aborts_with_field_name
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"

        [git]
        repos = ["ok", 3]
      TOML

      assert_includes stderr, "git.repos"
    end

    def test_write_round_trips_through_load
      Dir.mktmpdir do |dir|
        with_config_path File.join(dir, "nested", "config.toml") do
          Config.write(
            repo: "owner/name",
            telegram: {
              bot_token: "token \"quoted\"",
              chat_ids: [123, -456]
            },
            schedule: { cron: "30 18 * * *" }
          )

          config = Config.load

          assert_equal "owner/name", config.repo
          assert_equal "token \"quoted\"", config.bot_token
          assert_equal [123, -456], config.chat_ids
          assert_equal "30 18 * * *", config.cron
        end
      end
    end

    def test_write_round_trips_backslashes_through_load
      Dir.mktmpdir do |dir|
        with_config_path File.join(dir, "config.toml") do
          Config.write(
            repo: "owner/name",
            telegram: {
              bot_token: "tok\\en\\with\\slashes",
              chat_ids: [123]
            },
            schedule: { cron: "0 9 * * *" }
          )

          config = Config.load

          assert_equal "tok\\en\\with\\slashes", config.bot_token
        end
      end
    end

    def test_write_persists_owner_only_permissions
      skip "chmod test relies on POSIX file permissions" if Gem.win_platform?

      Dir.mktmpdir do |dir|
        config_path = File.join(dir, "config.toml")
        with_config_path config_path do
          Config.write(
            repo: "owner/name",
            telegram: {
              bot_token: "token",
              chat_ids: [123]
            },
            schedule: { cron: "0 9 * * *" }
          )

          mode = File.stat(config_path).mode & 0o777
          assert_equal 0o600, mode, "expected config file to be chmod 0600"
        end
      end
    end

    def test_missing_telegram_section_aborts_with_helpful_message
      stderr = capture_abort_for <<~TOML
        repo = "owner/name"

        [schedule]
        cron = "0 9 * * *"
      TOML

      assert_includes stderr, "missing [telegram] section"
    end

    private

    def capture_abort_for(contents)
      with_config(contents) { capture_abort { Config.load } }
    end

    def capture_abort
      _stdout, stderr = capture_io do
        assert_raises(SystemExit) { yield }
      end
      stderr
    end

    def with_config(contents)
      Dir.mktmpdir do |dir|
        config_path = File.join(dir, "config.toml")
        File.write(config_path, contents)
        with_config_path(config_path) { yield }
      end
    end

    def with_config_path(config_path)
      previous = ENV["SHIPPED_CONFIG"]
      ENV["SHIPPED_CONFIG"] = config_path
      yield
    ensure
      ENV["SHIPPED_CONFIG"] = previous
    end
  end
end
