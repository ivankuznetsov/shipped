# frozen_string_literal: true

require "date"
require "time"

require "test_helper"
require "shipped/store"

module Shipped
  class StoreTest < Minitest::Test
    def test_since_date_maps_known_scopes
      assert_equal Date.today, Store.since_date(:today)
      assert_equal Date.today - 7, Store.since_date(:week)
      assert_equal Date.today - 30, Store.since_date(:month)
    end

    def test_since_date_defaults_unknown_scope_to_today
      assert_equal Date.today, Store.since_date(:yesterday)
    end

    def test_lines_on_returns_chomped_lines_for_day
      with_store do |store|
        time = Time.iso8601("2026-06-12T09:15:00Z")
        store.append(time, "first")
        store.append(time, "second")

        assert_equal ["- 09:15  first", "- 09:15  second"], store.lines_on(Date.new(2026, 6, 12))
      end
    end

    def test_lines_on_returns_empty_array_when_day_file_is_absent
      with_store do |store|
        assert_equal [], store.lines_on(Date.new(2026, 6, 12))
      end
    end

    def test_entries_since_week_keeps_boundary_and_excludes_older_entries
      with_store do |store|
        boundary = Date.today - 7
        older = boundary - 1

        store.append(Time.new(older.year, older.month, older.day, 9, 0, 0), "too old")
        store.append(Time.new(boundary.year, boundary.month, boundary.day, 10, 0, 0), "boundary")

        entries = store.entries_since(:week)

        assert_equal [[boundary, "- 10:00  boundary"]], entries
      end
    end

    private

    def with_store
      Dir.mktmpdir do |dir|
        yield Store.new(dir)
      end
    end
  end
end
