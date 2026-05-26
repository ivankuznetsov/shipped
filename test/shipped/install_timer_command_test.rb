# frozen_string_literal: true

require "stringio"

require "test_helper"
require "shipped/config"
require "shipped/install_timer_command"

module Shipped
  class InstallTimerCommandTest < Minitest::Test
    ConfigRecord = Struct.new(:repo, :bot_token, :chat_ids, :cron)
    Status = Struct.new(:success?)

    def test_linux_writes_systemd_service_and_timer
      writer = FakeWriter.new
      runner = FakeRunner.new

      with_config("0 9 * * *") do
        result = InstallTimerCommand.new(
          writer: writer,
          runner: runner,
          host_os: "linux-gnu",
          bin: "/usr/local/bin/shipped",
          home: "/home/test",
          path: "/usr/local/bin:/usr/bin:/bin",
          stdout: StringIO.new,
          stderr: StringIO.new
        ).run

        assert_equal 0, result
      end

      assert_equal linux_service, writer.writes.fetch("/home/test/.config/systemd/user/shipped.service")
      assert_equal linux_timer, writer.writes.fetch("/home/test/.config/systemd/user/shipped.timer")
      assert_equal [
        ["systemctl", "--user", "daemon-reload"],
        ["systemctl", "--user", "enable", "--now", "shipped.timer"]
      ], runner.calls
    end

    def test_macos_writes_launchd_plist
      writer = FakeWriter.new
      runner = FakeRunner.new

      with_config("30 18 * * *") do
        result = InstallTimerCommand.new(
          writer: writer,
          runner: runner,
          host_os: "darwin22",
          bin: "/usr/local/bin/shipped",
          home: "/Users/test",
          uid: 501,
          path: "/usr/local/bin:/usr/bin:/bin",
          stdout: StringIO.new,
          stderr: StringIO.new
        ).run

        assert_equal 0, result
      end

      path = "/Users/test/Library/LaunchAgents/dev.shipped.send.plist"
      assert_equal macos_plist, writer.writes.fetch(path)
      assert_equal [
        ["launchctl", "bootout", "gui/501", path],
        ["launchctl", "bootstrap", "gui/501", path]
      ], runner.calls
    end

    def test_macos_rejects_all_star_cron_without_writing_files
      writer = FakeWriter.new
      stderr = StringIO.new

      with_config("* * * * *") do
        error = assert_raises(SystemExit) do
          InstallTimerCommand.new(
            writer: writer,
            runner: FakeRunner.new,
            host_os: "darwin22",
            bin: "/usr/local/bin/shipped",
            home: "/Users/test",
            uid: 501,
            stdout: StringIO.new,
            stderr: stderr
          ).run
        end

        assert_equal 1, error.status
      end

      assert_empty writer.writes
      assert_includes stderr.string, "launchd requires at least one of minute or hour"
    end

    def test_shipped_bin_falls_back_to_program_name_when_gem_path_missing
      writer = FakeWriter.new
      runner = FakeRunner.new

      Gem.stub(:bin_path, ->(*) { raise Gem::Exception, "not found" }) do
        with_config("0 9 * * *") do
          InstallTimerCommand.new(
            writer: writer,
            runner: runner,
            host_os: "linux-gnu",
            home: "/home/test",
            path: "/usr/local/bin:/usr/bin:/bin",
            stdout: StringIO.new,
            stderr: StringIO.new
          ).run
        end
      end

      service = writer.writes.fetch("/home/test/.config/systemd/user/shipped.service")
      assert_includes service, "ExecStart=#{File.expand_path($PROGRAM_NAME)} send"
    end

    def test_unsupported_cron_aborts_without_writing_files
      writer = FakeWriter.new
      stderr = StringIO.new

      with_config("*/5 * * * *") do
        error = assert_raises(SystemExit) do
          InstallTimerCommand.new(
            writer: writer,
            runner: FakeRunner.new,
            host_os: "linux-gnu",
            bin: "/usr/local/bin/shipped",
            home: "/home/test",
            stdout: StringIO.new,
            stderr: stderr
          ).run
        end

        assert_equal 1, error.status
      end

      assert_empty writer.writes
      assert_includes stderr.string, "only 'min hour * * *' cron expressions are supported"
    end

    def test_unsupported_host_os_aborts_without_writing_files
      writer = FakeWriter.new
      stderr = StringIO.new

      with_config("0 9 * * *") do
        error = assert_raises(SystemExit) do
          InstallTimerCommand.new(
            writer: writer,
            runner: FakeRunner.new,
            host_os: "freebsd",
            bin: "/usr/local/bin/shipped",
            home: "/home/test",
            stdout: StringIO.new,
            stderr: stderr
          ).run
        end

        assert_equal 1, error.status
      end

      assert_empty writer.writes
      assert_includes stderr.string, "supports Linux and macOS only"
    end

    private

    def with_config(cron)
      config = ConfigRecord.new("owner/name", "token", [123], cron)
      Config.stub(:load, config) { yield }
    end

    def linux_service
      <<~SERVICE
        [Unit]
        Description=Send shipped Telegram digest

        [Service]
        Type=oneshot
        Environment=PATH=/usr/local/bin:/usr/bin:/bin
        ExecStart=/usr/local/bin/shipped send
      SERVICE
    end

    def linux_timer
      <<~TIMER
        [Unit]
        Description=Run shipped Telegram digest

        [Timer]
        OnCalendar=*-*-* 09:00:00
        Persistent=true

        [Install]
        WantedBy=timers.target
      TIMER
    end

    def macos_plist
      <<~PLIST
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key>
          <string>dev.shipped.send</string>
          <key>ProgramArguments</key>
          <array>
            <string>/usr/local/bin/shipped</string>
            <string>send</string>
          </array>
          <key>EnvironmentVariables</key>
          <dict>
            <key>PATH</key>
            <string>/usr/local/bin:/usr/bin:/bin</string>
          </dict>
          <key>StartCalendarInterval</key>
          <dict>
            <key>Hour</key>
            <integer>18</integer>
            <key>Minute</key>
            <integer>30</integer>
          </dict>
          <key>StandardErrorPath</key>
          <string>/Users/test/Library/Logs/shipped.log</string>
          <key>StandardOutPath</key>
          <string>/Users/test/Library/Logs/shipped.log</string>
        </dict>
        </plist>
      PLIST
    end

    class FakeWriter
      attr_reader :writes

      def initialize
        @writes = {}
      end

      def write(path, content)
        @writes[path] = content
      end
    end

    class FakeRunner
      attr_reader :calls

      def initialize
        @calls = []
      end

      def call(argv)
        @calls << argv
        ["", "", Status.new(true)]
      end
    end
  end
end
