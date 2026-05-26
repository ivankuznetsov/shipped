# frozen_string_literal: true

require "date"
require "time"

require "test_helper"
require "shipped/digest"

module Shipped
  class DigestTest < Minitest::Test
    PullRequest = Struct.new(:title, :number, :author, :url, :merged_at)

    def test_builds_digest_for_three_prs
      digest = Digest.build(
        prs: [
          pr(title: "Add config", number: 1, author: "alice"),
          pr(title: "Fetch PRs", number: 2, author: "bob"),
          pr(title: "Send digest", number: 3, author: "carol")
        ],
        date: Date.new(2026, 5, 26)
      )

      expected = <<~TEXT.chomp
        *Shipped on 2026\\-05\\-26*

        • [Add config](https://github.com/owner/name/pull/1) \\#1 by @alice
        • [Fetch PRs](https://github.com/owner/name/pull/2) \\#2 by @bob
        • [Send digest](https://github.com/owner/name/pull/3) \\#3 by @carol
      TEXT

      assert_equal expected, digest
    end

    def test_escapes_title_specials_once
      digest = Digest.build(
        prs: [pr(title: "_*[]()~`>#+-=|{}.!", number: 1, author: "alice")],
        date: Date.new(2026, 5, 26)
      )

      assert_includes digest, "\\_\\*\\[\\]\\(\\)\\~\\`\\>\\#\\+\\-\\=\\|\\{\\}\\.\\!"
    end

    def test_escapes_author_specials
      digest = Digest.build(
        prs: [pr(title: "Bump dependency", number: 1, author: "dependabot[bot]")],
        date: Date.new(2026, 5, 26)
      )

      assert_includes digest, "@dependabot\\[bot\\]"
    end

    def test_percent_encodes_closing_parenthesis_in_url
      digest = Digest.build(
        prs: [pr(title: "Odd URL", number: 1, author: "alice", url: "https://github.com/owner/name/pull/1)")],
        date: Date.new(2026, 5, 26)
      )

      assert_includes digest, "(https://github.com/owner/name/pull/1%29)"
    end

    def test_truncates_to_whole_bullets_with_footer
      prs = 100.times.map do |index|
        pr(title: "A shipped change with enough detail #{index} " + ("x" * 80), number: index + 1)
      end

      digest = Digest.build(prs: prs, date: Date.new(2026, 5, 26))

      assert_operator digest.bytesize, :<=, 4096
      assert_match(/… \\\((\d+) more\\\)\z/, digest)

      dropped = digest.match(/… \\\((\d+) more\\\)\z/)[1].to_i
      kept = digest.lines.count { |line| line.start_with?("• ") }
      assert_equal 100, kept + dropped
    end

    def test_exact_limit_does_not_add_footer
      base = Digest.build(prs: [pr(title: "x", number: 1)], date: Date.new(2026, 5, 26))
      title = "x" * (1 + (4096 - base.bytesize))

      digest = Digest.build(prs: [pr(title: title, number: 1)], date: Date.new(2026, 5, 26))

      assert_equal 4096, digest.bytesize
      refute_includes digest, "more"
    end

    def test_empty_prs_raise_argument_error
      assert_raises(ArgumentError) do
        Digest.build(prs: [], date: Date.new(2026, 5, 26))
      end
    end

    private

    def pr(title:, number:, author: "alice", url: nil)
      PullRequest.new(
        title,
        number,
        author,
        url || "https://github.com/owner/name/pull/#{number}",
        Time.iso8601("2026-05-26T09:00:00Z")
      )
    end
  end
end
