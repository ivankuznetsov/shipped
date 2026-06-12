# frozen_string_literal: true

require "date"
require "open3"
require "time"

module Shipped
  module GitLog
    Commit = Struct.new(:full_sha, :author_time, :subject)
    Error = Class.new(StandardError)

    module_function

    def repo_root(dir)
      stdout, _stderr, status = Open3.capture3("git", "-C", dir, "rev-parse", "--show-toplevel")
      return stdout.strip if status.success?

      nil
    rescue Errno::ENOENT
      abort "shipped: git CLI not found in PATH"
    end

    def commits(dir:, since_date:)
      email = user_email(dir)
      raise Error, "git user.email is not set" if email.empty?

      stdout = run_git(
        dir,
        "log",
        "--branches",
        "--no-merges",
        "--since=#{since_bound(since_date)}",
        "--pretty=format:%H%x09%aI%x09%ae%x09%s"
      )

      parse_commits(stdout, email, since_date)
    end

    def user_email(dir)
      stdout, stderr, status = Open3.capture3("git", "-C", dir, "config", "user.email")
      return stdout.strip if status.success?

      first_line = stderr.lines.first&.strip
      raise Error, first_line || "git user.email is not set"
    rescue Errno::ENOENT
      abort "shipped: git CLI not found in PATH"
    end
    private_class_method :user_email

    def run_git(dir, *argv)
      stdout, stderr, status = Open3.capture3("git", "-C", dir, *argv)
      return stdout if status.success?

      first_line = stderr.lines.first&.strip
      raise Error, first_line || "git failed"
    rescue Errno::ENOENT
      abort "shipped: git CLI not found in PATH"
    end
    private_class_method :run_git

    def since_bound(since_date)
      "#{since_date - 1} 00:00:00"
    end
    private_class_method :since_bound

    def parse_commits(stdout, email, since_date)
      stdout.lines(chomp: true).filter_map do |line|
        full_sha, author_iso, author_email, subject = line.split("\t", 4)
        next if [full_sha, author_iso, author_email, subject].any?(&:nil?)
        next unless author_email == email

        author_time = Time.iso8601(author_iso)
        next if author_time.to_date < since_date

        Commit.new(full_sha, author_time, subject)
      end
    end
    private_class_method :parse_commits
  end
end
