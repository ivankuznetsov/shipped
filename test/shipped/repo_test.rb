# frozen_string_literal: true

require "test_helper"
require "shipped/repo"

module Shipped
  class RepoTest < Minitest::Test
    Status = Struct.new(:success?)

    def test_detects_ssh_github_remote
      with_git_remote("git@github.com:owner/name.git") do
        assert_equal "owner/name", Repo.detect
      end
    end

    def test_detects_https_github_remote
      with_git_remote("https://github.com/owner/name") do
        assert_equal "owner/name", Repo.detect
      end
    end

    def test_strips_dot_git_suffix
      with_git_remote("https://github.com/owner/name.git") do
        assert_equal "owner/name", Repo.detect
      end
    end

    def test_non_github_url_aborts_with_clear_message
      with_git_remote("git@gitlab.com:owner/name.git") do
        stderr = capture_abort { Repo.detect }

        assert_includes stderr, "cannot read 'origin' remote"
        assert_includes stderr, "git@gitlab.com:owner/name.git"
      end
    end

    def test_failed_git_command_aborts_with_clear_message
      Open3.stub(:capture3, ["", "fatal", Status.new(false)]) do
        stderr = capture_abort { Repo.detect }

        assert_includes stderr, "cannot read 'origin' remote"
      end
    end

    private

    def with_git_remote(url)
      fake_capture = lambda do |*argv|
        assert_equal ["git", "remote", "get-url", "origin"], argv
        ["#{url}\n", "", Status.new(true)]
      end

      Open3.stub(:capture3, fake_capture) { yield }
    end

    def capture_abort
      _stdout, stderr = capture_io do
        assert_raises(SystemExit) { yield }
      end
      stderr
    end
  end
end
