# frozen_string_literal: true

module Shipped
  # Format-agnostic renderer over the entries returned by Store#entries_since.
  # New formats slot in without touching the call sites; render dispatches on
  # the format symbol.
  class Report
    FORMATTERS = %i[markdown telegram plain].freeze

    def initialize(entries:, format: :markdown)
      @entries = entries
      @format = format
      raise ArgumentError, "unknown format: #{format}" unless FORMATTERS.include?(format)
    end

    def render
      send("render_#{@format}")
    end

    private

    def render_markdown
      grouped = @entries.group_by(&:first)
      lines = grouped.flat_map do |date, items|
        ["## #{date.strftime("%A, %B %-d")}", "", *items.map { |_, l| l }, ""]
      end
      lines.join("\n")
    end

    def render_telegram
      # Telegram MarkdownV2 escapes; reused as-is from the markdown variant
      # with a header that highlights the day count.
      days = @entries.map(&:first).uniq.size
      header = "*Shipped \\(#{days} day#{"s" if days != 1}\\)*"
      [header, "", render_markdown].join("\n")
    end

    def render_plain
      @entries.map { |_, line| line.sub(/^- /, "") }.join("\n")
    end
  end
end
