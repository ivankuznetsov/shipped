# frozen_string_literal: true

require "shipped/version"
require "shipped/store"
require "shipped/report"
require "shipped/config"
require "shipped/repo"
require "shipped/github"
require "shipped/git_log"
require "shipped/digest"
require "shipped/telegram"
require "shipped/init_command"
require "shipped/send_command"
require "shipped/pull_git_command"
require "shipped/install_timer_command"

# Top-level namespace for the `shipped` CLI.
#
# Public API surface is intentionally minimal: each command in `bin/shipped`
# routes to one method on this module. Storage and report formatting live in
# their own files and are stable across versions.
module Shipped
  DEFAULT_STORE = File.expand_path("~/.local/share/shipped")

  module_function

  def add(text, store: default_store)
    store.append(Time.now, text)
  end

  def report(since: :today, format: :markdown, store: default_store)
    entries = store.entries_since(since)
    Report.new(entries: entries, format: format).render
  end

  def default_store
    @default_store ||= Store.new(DEFAULT_STORE)
  end
end
