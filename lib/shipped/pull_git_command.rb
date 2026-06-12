# frozen_string_literal: true

require "set"

require "shipped/config"
require "shipped/git_log"
require "shipped/store"

module Shipped
  class PullGitCommand
    def initialize(since: :today, dry_run: false, stdout: $stdout, stderr: $stderr, store: nil, cwd: Dir.pwd)
      @since = since
      @dry_run = dry_run
      @stdout = stdout
      @stderr = stderr
      @store = store || Shipped.default_store
      @cwd = cwd
    end

    def run
      since_date = Store.since_date(@since)
      scanned = scan_repos(repo_paths, since_date)
      return no_usable_repos if scanned.empty?

      entries = new_entries(scanned)
      if entries.empty?
        @stdout.puts "shipped: no new git commits to pull"
      elsif @dry_run
        entries.each { |entry| @stdout.puts preview_line(entry) }
      else
        entries.each { |entry| @store.append(entry.author_time, entry.text) }
      end

      @stdout.puts summary(entries)
      0
    end

    private

    Entry = Struct.new(:repo_root, :repo_name, :author_time, :short_sha, :text)

    def repo_paths
      configured = if File.exist?(Config.path)
                     Config.load.git_repos.map { |path| File.expand_path(path, @cwd) }
                   else
                     []
                   end

      configured.empty? ? [File.expand_path(@cwd)] : configured
    end

    def scan_repos(paths, since_date)
      paths.filter_map do |path|
        root = GitLog.repo_root(path)
        unless root
          @stderr.puts "shipped: #{path} is not a git repo; skipping"
          next
        end

        commits = GitLog.commits(dir: root, since_date: since_date)
        { root: root, commits: commits.sort_by(&:author_time) }
      rescue GitLog::Error => e
        @stderr.puts "shipped: #{root || path}: #{e.message}; skipping"
        nil
      end
    end

    def no_usable_repos
      @stderr.puts "shipped: no usable git repos found"
      1
    end

    def new_entries(scanned)
      seen = Set.new
      scanned.flat_map do |repo|
        repo[:commits].map { |commit| build_entry(repo[:root], commit) }
      end.sort_by { |entry| [entry.author_time, entry.repo_name, entry.short_sha] }.filter_map do |entry|
        next if seen.include?(entry.short_sha) || already_stored?(entry)

        seen << entry.short_sha
        entry
      end
    end

    def build_entry(repo_root, commit)
      short_sha = commit.full_sha[0, 7]
      repo_name = File.basename(repo_root)
      Entry.new(
        repo_root,
        repo_name,
        commit.author_time,
        short_sha,
        "#{commit.subject} (#{repo_name} #{short_sha})"
      )
    end

    def already_stored?(entry)
      token = " #{entry.short_sha})"
      @store.lines_on(entry.author_time.to_date).any? { |line| line.include?(token) }
    end

    def preview_line(entry)
      "#{entry.author_time.to_date}: - #{entry.author_time.strftime("%H:%M")}  #{entry.text}"
    end

    def summary(entries)
      suffix = @dry_run ? " (dry run)" : ""
      return "pulled 0 commits#{suffix}" if entries.empty?

      repo_count = entries.map(&:repo_root).uniq.size
      "pulled #{entries.size} #{plural(entries.size, "commit")} from #{repo_count} #{plural(repo_count, "repo")}#{suffix}"
    end

    def plural(count, noun)
      count == 1 ? noun : "#{noun}s"
    end
  end
end
