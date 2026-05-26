# frozen_string_literal: true

require "open3"

module Shipped
  module Repo
    module_function

    def detect
      stdout, _stderr, status = Open3.capture3("git", "remote", "get-url", "origin")
      abort missing_origin_message unless status.success?

      parse(stdout.strip)
    rescue Errno::ENOENT
      abort "shipped: git CLI not found in PATH"
    end

    def parse(url)
      match = url.match(%r{\Agit@github\.com:([^/\s]+)/([^/\s]+)\z}) ||
              url.match(%r{\Ahttps://github\.com/([^/\s]+)/([^/\s]+)\z})
      return "#{match[1]}/#{match[2].sub(/\.git\z/, "")}" if match

      abort "#{missing_origin_message} Offending URL: #{url}"
    end
    private_class_method :parse

    def missing_origin_message
      "shipped: cannot read 'origin' remote (run inside a git repo with an origin remote)."
    end
    private_class_method :missing_origin_message
  end
end
