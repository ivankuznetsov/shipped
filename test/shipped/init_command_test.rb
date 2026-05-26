# frozen_string_literal: true

require "stringio"

require "test_helper"
require "shipped/config"
require "shipped/init_command"

module Shipped
  class InitCommandTest < Minitest::Test
    def test_writes_config_from_prompts
      Dir.mktmpdir do |dir|
        with_config_path File.join(dir, "config.toml") do
          stdout = StringIO.new
          stderr = StringIO.new
          stdin = StringIO.new("token\n123, -456\n")

          Repo.stub(:detect, "owner/name") do
            result = InitCommand.new(stdin: stdin, stdout: stdout, stderr: stderr).run

            assert_equal 0, result
          end

          config = Config.load
          assert_equal "owner/name", config.repo
          assert_equal "token", config.bot_token
          assert_equal [123, -456], config.chat_ids
          assert_equal "0 9 * * *", config.cron
          assert_includes stdout.string, "shipped: wrote #{Config.path}"
          assert_empty stderr.string
        end
      end
    end

    def test_existing_config_aborts_without_overwriting
      Dir.mktmpdir do |dir|
        config_path = File.join(dir, "config.toml")
        File.write(config_path, "original")

        with_config_path config_path do
          stderr = StringIO.new

          Repo.stub(:detect, "owner/name") do
            error = assert_raises(SystemExit) do
              InitCommand.new(stdin: StringIO.new, stdout: StringIO.new, stderr: stderr).run
            end

            assert_equal 1, error.status
          end

          assert_includes stderr.string, "config already exists"
          assert_equal "original", File.read(config_path)
        end
      end
    end

    def test_malformed_chat_ids_abort_after_three_attempts
      Dir.mktmpdir do |dir|
        with_config_path File.join(dir, "config.toml") do
          stderr = StringIO.new
          stdin = StringIO.new("token\nabc\n1, two\n\n")

          Repo.stub(:detect, "owner/name") do
            error = assert_raises(SystemExit) do
              InitCommand.new(stdin: stdin, stdout: StringIO.new, stderr: stderr).run
            end

            assert_equal 1, error.status
          end

          assert_equal 4, stderr.string.scan("chat ids must be comma-separated integers").size
          refute File.exist?(Config.path)
        end
      end
    end

    private

    def with_config_path(config_path)
      previous = ENV["SHIPPED_CONFIG"]
      ENV["SHIPPED_CONFIG"] = config_path
      yield
    ensure
      ENV["SHIPPED_CONFIG"] = previous
    end
  end
end
