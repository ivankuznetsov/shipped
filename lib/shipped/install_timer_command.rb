# frozen_string_literal: true

require "cgi"
require "fileutils"
require "open3"
require "rbconfig"

require "shipped/config"

module Shipped
  class InstallTimerCommand
    CRON_ERROR = "shipped: only 'min hour * * *' cron expressions are supported in v1"
    LAUNCHD_EMPTY_INTERVAL_ERROR =
      "shipped: launchd requires at least one of minute or hour to be set; '* * * * *' is not supported on macOS"
    LABEL = "dev.shipped.send"

    Schedule = Struct.new(:minute, :hour)

    def initialize(
      writer: FileWriter.new,
      runner: CommandRunner.new,
      host_os: RbConfig::CONFIG["host_os"],
      bin: nil,
      home: Dir.home,
      uid: Process.uid,
      stdout: $stdout,
      stderr: $stderr,
      path: ENV["PATH"].to_s
    )
      @writer = writer
      @runner = runner
      @host_os = host_os
      @bin = bin
      @home = home
      @uid = uid
      @stdout = stdout
      @stderr = stderr
      @path = path
    end

    def run
      detected_platform = platform
      fail!("shipped: install-timer supports Linux and macOS only") unless detected_platform

      cfg = Config.load
      schedule = parse_cron(cfg.cron)

      case detected_platform
      when :linux
        install_systemd(schedule)
      when :macos
        install_launchd(schedule)
      end

      0
    end

    private

    def platform
      case @host_os
      when /linux/i
        :linux
      when /darwin/i
        :macos
      end
    end

    def parse_cron(cron)
      fields = cron.to_s.split(/\s+/)
      fail!(CRON_ERROR) unless fields.size == 5

      minute, hour, dom, month, dow = fields
      fail!(CRON_ERROR) unless dom == "*" && month == "*" && dow == "*"

      Schedule.new(parse_time_field(minute, 0..59), parse_time_field(hour, 0..23))
    end

    def parse_time_field(field, range)
      return nil if field == "*"
      fail!(CRON_ERROR) unless field.match?(/\A\d+\z/)

      value = Integer(field, 10)
      fail!(CRON_ERROR) unless range.cover?(value)

      value
    end

    def install_systemd(schedule)
      user_dir = File.join(@home, ".config", "systemd", "user")
      service_path = File.join(user_dir, "shipped.service")
      timer_path = File.join(user_dir, "shipped.timer")

      @writer.write(service_path, systemd_service)
      @writer.write(timer_path, systemd_timer(schedule))

      begin
        run!(["systemctl", "--user", "daemon-reload"])
        run!(["systemctl", "--user", "enable", "--now", "shipped.timer"])
      rescue SystemExit
        @stderr.puts "shipped: partial install left unit files at #{service_path} and #{timer_path}; remove them before retrying install-timer"
        raise
      end

      user = ENV.fetch("USER", "$USER")
      @stdout.puts "shipped: installed systemd user timer. If it does not fire while logged out, run: loginctl enable-linger #{user}"
    end

    def install_launchd(schedule)
      fail!(LAUNCHD_EMPTY_INTERVAL_ERROR) if schedule.minute.nil? && schedule.hour.nil?

      plist_path = File.join(@home, "Library", "LaunchAgents", "#{LABEL}.plist")
      @writer.write(plist_path, launchd_plist(schedule))

      @runner.call(["launchctl", "bootout", "gui/#{@uid}", plist_path])
      run!(["launchctl", "bootstrap", "gui/#{@uid}", plist_path])

      @stdout.puts "shipped: installed launchd timer"
    end

    def systemd_service
      <<~SERVICE
        [Unit]
        Description=Send shipped Telegram digest

        [Service]
        Type=oneshot
        Environment=PATH=#{@path}
        ExecStart=#{shipped_bin} send
      SERVICE
    end

    def systemd_timer(schedule)
      <<~TIMER
        [Unit]
        Description=Run shipped Telegram digest

        [Timer]
        OnCalendar=#{systemd_calendar(schedule)}
        Persistent=true

        [Install]
        WantedBy=timers.target
      TIMER
    end

    def systemd_calendar(schedule)
      hour = schedule.hour.nil? ? "*" : format("%02d", schedule.hour)
      minute = schedule.minute.nil? ? "*" : format("%02d", schedule.minute)
      "*-*-* #{hour}:#{minute}:00"
    end

    def launchd_plist(schedule)
      interval_lines = []
      unless schedule.hour.nil?
        interval_lines << "    <key>Hour</key>"
        interval_lines << "    <integer>#{schedule.hour}</integer>"
      end
      unless schedule.minute.nil?
        interval_lines << "    <key>Minute</key>"
        interval_lines << "    <integer>#{schedule.minute}</integer>"
      end

      <<~PLIST
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key>
          <string>#{LABEL}</string>
          <key>ProgramArguments</key>
          <array>
            <string>#{xml(shipped_bin)}</string>
            <string>send</string>
          </array>
          <key>EnvironmentVariables</key>
          <dict>
            <key>PATH</key>
            <string>#{xml(@path)}</string>
          </dict>
          <key>StartCalendarInterval</key>
          <dict>
        #{interval_lines.join("\n")}
          </dict>
          <key>StandardErrorPath</key>
          <string>#{xml(log_path)}</string>
          <key>StandardOutPath</key>
          <string>#{xml(log_path)}</string>
        </dict>
        </plist>
      PLIST
    end

    def log_path
      File.join(@home, "Library", "Logs", "shipped.log")
    end

    def run!(argv)
      _stdout, stderr, status = @runner.call(argv)
      return if status.success?

      @stderr.puts stderr
      fail!("shipped: command failed: #{argv.join(" ")}")
    end

    def shipped_bin
      @bin ||= resolve_shipped_bin
    end

    def resolve_shipped_bin
      Gem.bin_path("shipped", "shipped")
    rescue Gem::Exception
      File.expand_path($PROGRAM_NAME)
    end

    def xml(value)
      CGI.escapeHTML(value.to_s)
    end

    def fail!(message)
      @stderr.puts message
      raise SystemExit, 1
    end

    class FileWriter
      def write(path, content)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, content)
      end
    end

    class CommandRunner
      def call(argv)
        Open3.capture3(*argv)
      end
    end
  end
end
