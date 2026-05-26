# frozen_string_literal: true

require "json"
require "open3"
require "time"

module Shipped
  module Github
    PullRequest = Struct.new(:title, :number, :author, :url, :merged_at)

    module_function

    def merged_prs(repo:, window_start:, window_end:, now: Time.now)
      window_end ||= now
      branch = default_branch(repo)
      stdout = run_gh(
        "api",
        "-X",
        "GET",
        "/repos/#{repo}/pulls",
        "-f",
        "state=closed",
        "-f",
        "base=#{branch}",
        "-f",
        "sort=updated",
        "-f",
        "direction=desc",
        "-f",
        "per_page=100",
        "--paginate"
      )

      parse_paginated_json(stdout).filter_map do |raw_pr|
        merged_at = raw_pr["merged_at"]
        next if merged_at.nil?

        merged_time = Time.iso8601(merged_at)
        next unless merged_time >= window_start && merged_time <= window_end

        PullRequest.new(
          raw_pr["title"],
          raw_pr["number"],
          raw_pr.dig("user", "login"),
          raw_pr["html_url"],
          merged_time
        )
      end.sort_by(&:merged_at)
    end

    def default_branch(repo)
      default_branches[repo] ||= run_gh("api", "/repos/#{repo}", "--jq", ".default_branch").strip
    end
    private_class_method :default_branch

    def default_branches
      @default_branches ||= {}
    end
    private_class_method :default_branches

    def run_gh(*argv)
      stdout, stderr, status = Open3.capture3("gh", *argv)
      return stdout if status.success?

      first_line = stderr.lines.first&.strip
      abort "shipped: gh failed: #{first_line || "unknown error"}"
    rescue Errno::ENOENT
      abort "shipped: gh CLI not found in PATH"
    end
    private_class_method :run_gh

    def parse_paginated_json(stdout)
      parsed = JSON.parse(stdout)
      return parsed if parsed.is_a?(Array)

      [parsed]
    rescue JSON::ParserError
      split_json_values(stdout).flat_map do |json|
        value = JSON.parse(json)
        value.is_a?(Array) ? value : [value]
      end
    end
    private_class_method :parse_paginated_json

    def split_json_values(stdout)
      values = []
      start_index = nil
      depth = 0
      in_string = false
      escaped = false

      stdout.each_char.with_index do |char, index|
        if in_string
          escaped = if escaped
                      false
                    elsif char == "\\"
                      true
                    elsif char == "\""
                      in_string = false
                      false
                    else
                      false
                    end
          next
        end

        case char
        when "\""
          in_string = true
        when "{", "["
          start_index ||= index
          depth += 1
        when "}", "]"
          depth -= 1
          if depth.zero? && start_index
            values << stdout[start_index..index]
            start_index = nil
          end
        end
      end

      values
    end
    private_class_method :split_json_values
  end
end
