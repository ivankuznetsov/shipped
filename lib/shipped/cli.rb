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
        warn "pull-git: not yet implemented"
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
          shipped pull-git
          shipped --version
      U
    end
  end
end
