# frozen_string_literal: true

require "date"
require "time"

require "test_helper"
require "shipped/git_log"

module Shipped
  class GitLogTest < Minitest::Test
    Status = Struct.new(:success?)

    def setup
      @since_date = Date.new(2026, 6, 12)
    end

    def test_parses_commits_from_git_log_output
      first_sha = "a" * 40
      second_sha = "b" * 40
      stdout = [
        record(first_sha, "2026-06-12T09:15:00+00:00", "me@example.com", "First commit"),
        record(second_sha, "2026-06-12T10:20:00+00:00", "me@example.com", "Second commit")
      ].join("\n")

      with_git_log(stdout) do
        commits = GitLog.commits(dir: "/repo", since_date: @since_date)

        assert_equal [first_sha, second_sha], commits.map(&:full_sha)
        assert_equal [Time.iso8601("2026-06-12T09:15:00+00:00"), Time.iso8601("2026-06-12T10:20:00+00:00")],
                     commits.map(&:author_time)
        assert_equal ["First commit", "Second commit"], commits.map(&:subject)
      end
    end

    def test_filters_commits_by_exact_author_email
      stdout = [
        record("a" * 40, "2026-06-12T09:15:00+00:00", "me@example.com", "Mine"),
        record("b" * 40, "2026-06-12T10:20:00+00:00", "not-me@example.com.evil", "Not mine")
      ].join("\n")

      with_git_log(stdout) do
        commits = GitLog.commits(dir: "/repo", since_date: @since_date)

        assert_equal ["Mine"], commits.map(&:subject)
      end
    end

    def test_empty_git_log_output_returns_empty_array
      with_git_log("") do
        assert_equal [], GitLog.commits(dir: "/repo", since_date: @since_date)
      end
    end

    def test_subjects_can_contain_tabs
      stdout = record("a" * 40, "2026-06-12T09:15:00+00:00", "me@example.com", "Fix\twith tab")

      with_git_log(stdout) do
        commits = GitLog.commits(dir: "/repo", since_date: @since_date)

        assert_equal ["Fix\twith tab"], commits.map(&:subject)
      end
    end

    def test_filters_records_before_since_date_by_author_date
      stdout = [
        record("a" * 40, "2026-06-11T23:59:00+00:00", "me@example.com", "Too old"),
        record("b" * 40, "2026-06-12T00:00:00+00:00", "me@example.com", "Boundary")
      ].join("\n")

      with_git_log(stdout) do
        commits = GitLog.commits(dir: "/repo", since_date: @since_date)

        assert_equal ["Boundary"], commits.map(&:subject)
      end
    end

    def test_keeps_records_on_since_date_boundary
      stdout = record("a" * 40, "2026-06-12T00:00:00+00:00", "me@example.com", "Boundary")

      with_git_log(stdout) do
        commits = GitLog.commits(dir: "/repo", since_date: @since_date)

        assert_equal ["Boundary"], commits.map(&:subject)
      end
    end

    def test_repo_root_returns_toplevel_for_git_repo
      capture = lambda do |*argv|
        assert_equal ["git", "-C", "/repo/subdir", "rev-parse", "--show-toplevel"], argv
        ["/repo\n", "", Status.new(true)]
      end

      Open3.stub(:capture3, capture) do
        assert_equal "/repo", GitLog.repo_root("/repo/subdir")
      end
    end

    def test_repo_root_returns_nil_for_non_repo
      capture = lambda do |*argv|
        assert_equal ["git", "-C", "/tmp", "rev-parse", "--show-toplevel"], argv
        ["", "fatal: not a git repository", Status.new(false)]
      end

      Open3.stub(:capture3, capture) do
        assert_nil GitLog.repo_root("/tmp")
      end
    end

    def test_missing_git_binary_aborts_with_exact_message
      Open3.stub(:capture3, ->(*) { raise Errno::ENOENT }) do
        stderr = capture_abort { GitLog.repo_root("/repo") }

        assert_equal "shipped: git CLI not found in PATH", stderr.strip
      end
    end

    def test_git_log_failure_raises_non_fatal_error
      capture = lambda do |*argv|
        if argv == ["git", "-C", "/repo", "config", "user.email"]
          ["me@example.com\n", "", Status.new(true)]
        else
          ["", "fatal: bad revision\nmore detail", Status.new(false)]
        end
      end

      Open3.stub(:capture3, capture) do
        error = assert_raises(GitLog::Error) { GitLog.commits(dir: "/repo", since_date: @since_date) }

        assert_equal "fatal: bad revision", error.message
      end
    end

    def test_empty_git_user_email_raises_non_fatal_error
      capture = lambda do |*argv|
        assert_equal ["git", "-C", "/repo", "config", "user.email"], argv
        ["\n", "", Status.new(true)]
      end

      Open3.stub(:capture3, capture) do
        error = assert_raises(GitLog::Error) { GitLog.commits(dir: "/repo", since_date: @since_date) }

        assert_equal "git user.email is not set", error.message
      end
    end

    def test_unset_git_user_email_raises_non_fatal_error
      capture = lambda do |*argv|
        assert_equal ["git", "-C", "/repo", "config", "user.email"], argv
        ["", "", Status.new(false)]
      end

      Open3.stub(:capture3, capture) do
        error = assert_raises(GitLog::Error) { GitLog.commits(dir: "/repo", since_date: @since_date) }

        assert_equal "git user.email is not set", error.message
      end
    end

    private

    def record(sha, author_time, author_email, subject)
      [sha, author_time, author_email, subject].join("\t")
    end

    def with_git_log(log_stdout, email: "me@example.com")
      capture = lambda do |*argv|
        case argv
        when ["git", "-C", "/repo", "config", "user.email"]
          ["#{email}\n", "", Status.new(true)]
        else
          assert_log_argv(argv)
          [log_stdout, "", Status.new(true)]
        end
      end

      Open3.stub(:capture3, capture) { yield }
    end

    def assert_log_argv(argv)
      assert_equal "git", argv[0]
      assert_equal "-C", argv[1]
      assert_equal "/repo", argv[2]
      assert_equal "log", argv[3]
      assert_includes argv, "--branches"
      assert_includes argv, "--no-merges"
      assert_includes argv, "--since=2026-06-11 00:00:00"
      assert_includes argv, "--pretty=format:%H%x09%aI%x09%ae%x09%s"
    end

    def capture_abort
      _stdout, stderr = capture_io do
        assert_raises(SystemExit) { yield }
      end
      stderr
    end
  end
end
