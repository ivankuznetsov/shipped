# frozen_string_literal: true

require "fileutils"
require "stringio"
require "time"

require "test_helper"
require "shipped"
require "shipped/pull_git_command"

module Shipped
  class PullGitCommandTest < Minitest::Test
    Commit = GitLog::Commit

    def setup
      @today = Date.today
    end

    def test_appends_today_commits_from_configured_repo
      with_store_and_config(repos: ["/work/repo"]) do |store|
        commits = [
          commit("abc1234567890", time_on(@today, 9, 15), "Add thing"),
          commit("def5678901234", time_on(@today, 10, 20), "Fix thing")
        ]
        stdout, stderr, result = run_command(store: store, roots: { "/work/repo" => "/work/repo" }, commits: { "/work/repo" => commits })

        assert_equal 0, result
        assert_empty stderr.string
        assert_equal [
          "- 09:15  Add thing (repo abc1234)",
          "- 10:20  Fix thing (repo def5678)"
        ], store.lines_on(@today)
        assert_includes stdout.string, "pulled 2 commits from 1 repo"
      end
    end

    def test_report_includes_pulled_entries_with_manual_entries
      with_store_and_config(repos: ["/work/repo"]) do |store|
        store.append(time_on(@today, 8, 0), "manual entry")
        commits = [commit("abc1234567890", time_on(@today, 9, 15), "Add thing")]

        run_command(store: store, roots: { "/work/repo" => "/work/repo" }, commits: { "/work/repo" => commits })
        report = Shipped.report(since: :today, store: store)

        assert_includes report, "- 08:00  manual entry"
        assert_includes report, "- 09:15  Add thing (repo abc1234)"
      end
    end

    def test_second_run_is_idempotent
      with_store_and_config(repos: ["/work/repo"]) do |store|
        commits = [commit("abc1234567890", time_on(@today, 9, 15), "Add thing")]
        roots = { "/work/repo" => "/work/repo" }
        commits_by_root = { "/work/repo" => commits }

        run_command(store: store, roots: roots, commits: commits_by_root)
        stdout, _stderr, result = run_command(store: store, roots: roots, commits: commits_by_root)

        assert_equal 0, result
        assert_equal ["- 09:15  Add thing (repo abc1234)"], store.lines_on(@today)
        assert_includes stdout.string, "shipped: no new git commits to pull"
        assert_includes stdout.string, "pulled 0 commits"
      end
    end

    def test_commit_lands_in_author_date_file
      yesterday = @today - 1

      with_store_and_config(repos: ["/work/repo"]) do |store|
        commits = [commit("abc1234567890", time_on(yesterday, 23, 50), "Late work")]

        run_command(
          store: store,
          since: :week,
          roots: { "/work/repo" => "/work/repo" },
          commits: { "/work/repo" => commits }
        )

        assert_equal ["- 23:50  Late work (repo abc1234)"], store.lines_on(yesterday)
        assert_equal [], store.lines_on(@today)
      end
    end

    def test_since_week_uses_shared_store_window
      with_store_and_config(repos: ["/work/repo"]) do |store|
        seen_since_dates = []

        run_command(
          store: store,
          since: :week,
          roots: { "/work/repo" => "/work/repo" },
          commits: { "/work/repo" => [] },
          seen_since_dates: seen_since_dates
        )

        assert_equal [Store.since_date(:week)], seen_since_dates
      end
    end

    def test_unknown_since_scope_matches_report_semantics
      with_store_and_config(repos: ["/work/repo"]) do |store|
        seen_since_dates = []

        run_command(
          store: store,
          since: :yesterday,
          roots: { "/work/repo" => "/work/repo" },
          commits: { "/work/repo" => [] },
          seen_since_dates: seen_since_dates
        )

        assert_equal [Store.since_date(:yesterday)], seen_since_dates
      end
    end

    def test_same_sha_reachable_from_two_repo_paths_is_appended_once
      with_store_and_config(repos: ["/work/repo-a", "/work/repo-b"]) do |store|
        same_commit = commit("abc1234567890", time_on(@today, 9, 15), "Shared commit")

        stdout, _stderr, result = run_command(
          store: store,
          roots: { "/work/repo-a" => "/work/repo-a", "/work/repo-b" => "/work/repo-b" },
          commits: { "/work/repo-a" => [same_commit], "/work/repo-b" => [same_commit] }
        )

        assert_equal 0, result
        assert_equal ["- 09:15  Shared commit (repo-a abc1234)"], store.lines_on(@today)
        assert_includes stdout.string, "pulled 1 commit from 1 repo"
      end
    end

    def test_dry_run_prints_preview_without_writing
      with_store_and_config(repos: ["/work/repo"]) do |store, store_root|
        commits = [commit("abc1234567890", time_on(@today, 9, 15), "Preview work")]

        stdout, _stderr, result = run_command(
          store: store,
          dry_run: true,
          roots: { "/work/repo" => "/work/repo" },
          commits: { "/work/repo" => commits }
        )

        assert_equal 0, result
        assert_empty Dir.glob(File.join(store_root, "*.md"))
        assert_includes stdout.string, "#{@today}: - 09:15  Preview work (repo abc1234)"
        assert_includes stdout.string, "pulled 1 commit from 1 repo (dry run)"
      end
    end

    def test_bad_path_warns_and_good_repo_is_processed
      with_store_and_config(repos: ["/work/missing", "/work/repo"]) do |store|
        commits = [commit("abc1234567890", time_on(@today, 9, 15), "Add thing")]

        _stdout, stderr, result = run_command(
          store: store,
          roots: { "/work/missing" => nil, "/work/repo" => "/work/repo" },
          commits: { "/work/repo" => commits }
        )

        assert_equal 0, result
        assert_includes stderr.string, "shipped: /work/missing is not a git repo; skipping"
        assert_equal ["- 09:15  Add thing (repo abc1234)"], store.lines_on(@today)
      end
    end

    def test_repo_with_unset_user_email_warns_and_good_repo_is_processed
      with_store_and_config(repos: ["/work/no-email", "/work/repo"]) do |store|
        commits = [commit("abc1234567890", time_on(@today, 9, 15), "Add thing")]

        _stdout, stderr, result = run_command(
          store: store,
          roots: { "/work/no-email" => "/work/no-email", "/work/repo" => "/work/repo" },
          commits: { "/work/no-email" => GitLog::Error.new("git user.email is not set"), "/work/repo" => commits }
        )

        assert_equal 0, result
        assert_includes stderr.string, "shipped: /work/no-email: git user.email is not set; skipping"
        assert_equal ["- 09:15  Add thing (repo abc1234)"], store.lines_on(@today)
      end
    end

    def test_missing_config_and_cwd_not_git_repo_returns_nonzero
      with_store_and_config(repos: nil) do |store|
        stdout, stderr, result = run_command(store: store, cwd: "/nowhere", roots: { "/nowhere" => nil }, commits: {})

        assert_equal 1, result
        assert_empty stdout.string
        assert_includes stderr.string, "shipped: /nowhere is not a git repo; skipping"
        assert_includes stderr.string, "shipped: no usable git repos found"
      end
    end

    def test_all_configured_paths_unusable_returns_nonzero
      with_store_and_config(repos: ["/work/missing", "/work/not-repo"]) do |store|
        _stdout, stderr, result = run_command(
          store: store,
          roots: { "/work/missing" => nil, "/work/not-repo" => nil },
          commits: {}
        )

        assert_equal 1, result
        assert_includes stderr.string, "shipped: /work/missing is not a git repo; skipping"
        assert_includes stderr.string, "shipped: /work/not-repo is not a git repo; skipping"
        assert_includes stderr.string, "shipped: no usable git repos found"
      end
    end

    def test_successful_zero_commit_run_prints_notice_and_summary
      with_store_and_config(repos: ["/work/repo"]) do |store|
        stdout, stderr, result = run_command(store: store, roots: { "/work/repo" => "/work/repo" }, commits: { "/work/repo" => [] })

        assert_equal 0, result
        assert_empty stderr.string
        assert_includes stdout.string, "shipped: no new git commits to pull"
        assert_equal "pulled 0 commits", stdout.string.lines.last.chomp
      end
    end

    private

    def run_command(store:, roots:, commits:, since: :today, dry_run: false, cwd: "/cwd", seen_since_dates: nil)
      stdout = StringIO.new
      stderr = StringIO.new
      repo_root = lambda { |path| roots.fetch(path) }
      git_commits = lambda do |dir:, since_date:|
        seen_since_dates << since_date if seen_since_dates
        result = commits.fetch(dir)
        raise result if result.is_a?(GitLog::Error)

        result
      end

      GitLog.stub(:repo_root, repo_root) do
        GitLog.stub(:commits, git_commits) do
          result = PullGitCommand.new(
            since: since,
            dry_run: dry_run,
            stdout: stdout,
            stderr: stderr,
            store: store,
            cwd: cwd
          ).run
          [stdout, stderr, result]
        end
      end
    end

    def with_store_and_config(repos:)
      Dir.mktmpdir do |dir|
        store_root = File.join(dir, "store")
        config_path = File.join(dir, "config.toml")
        previous = ENV["SHIPPED_CONFIG"]
        ENV["SHIPPED_CONFIG"] = config_path
        write_config(config_path, repos) unless repos.nil?

        yield Store.new(store_root), store_root
      ensure
        ENV["SHIPPED_CONFIG"] = previous
      end
    end

    def write_config(path, repos)
      repos_toml = repos.map(&:inspect).join(", ")
      File.write(path, <<~TOML)
        repo = "owner/name"

        [telegram]
        bot_token = "token"
        chat_ids = [123]

        [schedule]
        cron = "0 9 * * *"

        [git]
        repos = [#{repos_toml}]
      TOML
    end

    def commit(sha, author_time, subject)
      Commit.new(sha, author_time, subject)
    end

    def time_on(date, hour, minute)
      Time.new(date.year, date.month, date.day, hour, minute, 0)
    end
  end
end
