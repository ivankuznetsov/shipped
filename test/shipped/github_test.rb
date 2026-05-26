# frozen_string_literal: true

require "json"
require "time"

require "test_helper"
require "shipped/github"

module Shipped
  class GithubTest < Minitest::Test
    Status = Struct.new(:success?)

    def setup
      Github.instance_variable_set(:@default_branches, {})
      @window_start = Time.iso8601("2026-05-25T09:00:00Z")
      @window_end = Time.iso8601("2026-05-26T09:00:00Z")
    end

    def test_returns_prs_in_window_sorted_by_merged_at
      prs = [
        pr(title: "Second", number: 2, merged_at: "2026-05-25T13:00:00Z"),
        pr(title: "First", number: 1, merged_at: "2026-05-25T10:00:00Z"),
        pr(title: "Third", number: 3, merged_at: "2026-05-26T08:00:00Z")
      ]

      with_gh(default_branch: "main", pulls: prs) do
        result = Github.merged_prs(repo: "owner/name", window_start: @window_start, window_end: @window_end)

        assert_equal [1, 2, 3], result.map(&:number)
        assert_equal ["First", "Second", "Third"], result.map(&:title)
      end
    end

    def test_filters_prs_outside_window
      prs = [
        pr(title: "Before", number: 1, merged_at: "2026-05-25T08:59:59Z"),
        pr(title: "Inside", number: 2, merged_at: "2026-05-25T09:00:00Z"),
        pr(title: "After", number: 3, merged_at: "2026-05-26T09:00:01Z")
      ]

      with_gh(default_branch: "main", pulls: prs) do
        result = Github.merged_prs(repo: "owner/name", window_start: @window_start, window_end: @window_end)

        assert_equal [2], result.map(&:number)
      end
    end

    def test_filters_closed_but_unmerged_prs
      prs = [
        pr(title: "Merged", number: 1, merged_at: "2026-05-25T10:00:00Z"),
        pr(title: "Closed", number: 2, merged_at: nil)
      ]

      with_gh(default_branch: "main", pulls: prs) do
        result = Github.merged_prs(repo: "owner/name", window_start: @window_start, window_end: @window_end)

        assert_equal [1], result.map(&:number)
      end
    end

    def test_uses_paginated_gh_pull_request_query
      prs = 101.times.map do |index|
        pr(title: "PR #{index}", number: index, merged_at: "2026-05-25T10:00:00Z")
      end
      paginated_output = "#{JSON.generate(prs.first(100))}\n#{JSON.generate(prs.last(1))}"

      with_gh(default_branch: "trunk", pulls_stdout: paginated_output) do |calls|
        result = Github.merged_prs(repo: "owner/name", window_start: @window_start, window_end: @window_end)

        assert_equal 101, result.size
        assert_includes calls.last, "--paginate"
        assert_includes calls.last, "base=trunk"
      end
    end

    def test_gh_non_zero_aborts_with_first_stderr_line
      with_gh_responses(
        ["main\n", "", true],
        ["", "first line\nsecond line\n", false]
      ) do
        stderr = capture_abort do
          Github.merged_prs(repo: "owner/name", window_start: @window_start, window_end: @window_end)
        end

        assert_includes stderr, "shipped: gh failed: first line"
      end
    end

    def test_missing_gh_aborts_cleanly
      Open3.stub(:capture3, ->(*) { raise Errno::ENOENT }) do
        stderr = capture_abort do
          Github.merged_prs(repo: "owner/name", window_start: @window_start, window_end: @window_end)
        end

        assert_includes stderr, "gh CLI not found"
      end
    end

    def test_default_branch_is_cached_per_repo
      with_gh(default_branch: "main", pulls: []) do |calls|
        2.times do
          Github.merged_prs(repo: "owner/name", window_start: @window_start, window_end: @window_end)
        end

        default_branch_calls = calls.select { |argv| argv == ["gh", "api", "/repos/owner/name", "--jq", ".default_branch"] }
        assert_equal 1, default_branch_calls.size
      end
    end

    private

    def with_gh(default_branch:, pulls: nil, pulls_stdout: nil)
      pulls_stdout ||= JSON.generate(pulls)
      with_gh_responses(
        ["#{default_branch}\n", "", true],
        [pulls_stdout, "", true],
        [pulls_stdout, "", true]
      ) { |calls| yield calls }
    end

    def with_gh_responses(*responses)
      calls = []
      fake_capture = lambda do |*argv|
        calls << argv
        stdout, stderr, success = responses.shift
        [stdout, stderr, Status.new(success)]
      end

      Open3.stub(:capture3, fake_capture) { yield calls }
    end

    def pr(title:, number:, merged_at:)
      {
        "title" => title,
        "number" => number,
        "user" => { "login" => "author" },
        "html_url" => "https://github.com/owner/name/pull/#{number}",
        "merged_at" => merged_at
      }
    end

    def capture_abort
      _stdout, stderr = capture_io do
        assert_raises(SystemExit) { yield }
      end
      stderr
    end
  end
end
