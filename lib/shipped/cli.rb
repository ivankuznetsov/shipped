# frozen_string_literal: true

require "optparse"

module Shipped
  # Minimal argument parser. Dispatches to module methods on Shipped.
  # Each subcommand is just enough to be testable without pulling in Thor.
  class CLI
    def initialize(argv)
      @argv = argv.dup
    end

    def run
      cmd = @argv.shift
      case cmd
      when "add"
        text = @argv.join(" ")
        abort "usage: shipped add <text>" if text.empty?
        Shipped.add(text)
      when "report"
        since = parse_since
        format = parse_format
        puts Shipped.report(since: since, format: format)
      when "pull-git"
        exit Shipped::PullGitCommand.new(since: parse_since, dry_run: @argv.include?("--dry-run")).run
      when "init"
        exit Shipped::InitCommand.new.run
      when "install-timer"
        exit Shipped::InstallTimerCommand.new.run
      when "send"
        exit Shipped::SendCommand.new(dry_run: @argv.include?("--dry-run")).run
      when "help", "--help", "-h"
        puts usage
      when "--version", "-v"
        puts Shipped::VERSION
      else
        abort usage
      end
    end

    private

    def parse_since
      flag = @argv.find { |a| a.start_with?("--since=") }
      flag ? flag.split("=", 2).last.to_sym : :today
    end

    def parse_format
      flag = @argv.find { |a| a.start_with?("--format=") }
      flag ? flag.split("=", 2).last.to_sym : :markdown
    end

    def usage
      <<~U
        usage:
          shipped add <text>
          shipped report [--since=today|week|month] [--format=markdown|telegram|plain]
          shipped pull-git [--since=today|week|month] [--dry-run]
          shipped init
          shipped install-timer
          shipped send
          shipped --version
      U
    end
  end
end
