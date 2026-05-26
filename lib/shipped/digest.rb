# frozen_string_literal: true

require "date"

module Shipped
  module Digest
    TELEGRAM_LIMIT = 4096
    MARKDOWN_V2_SPECIALS = /([_*\[\]()~`>#+\-=|{}.!])/

    module_function

    def build(prs:, date:)
      raise ArgumentError, "prs cannot be empty" if prs.empty?

      header = "*Shipped on #{escape(date.iso8601)}*"
      bullets = prs.map { |pr| bullet_for(pr) }
      message = assemble(header, bullets)
      return message if message.bytesize <= TELEGRAM_LIMIT
      return message if bullets.one?

      truncate(header, bullets)
    end

    def escape(value)
      value.to_s.gsub(MARKDOWN_V2_SPECIALS) { |match| "\\#{match}" }
    end
    private_class_method :escape

    def bullet_for(pr)
      url = pr.url.to_s.gsub(")", "%29")
      "• [#{escape(pr.title)}](#{url}) \\##{pr.number} by @#{escape(pr.author)}"
    end
    private_class_method :bullet_for

    def truncate(header, bullets)
      kept = bullets.dup

      loop do
        dropped = bullets.size - kept.size
        footer = "… \\(#{dropped} more\\)"
        candidate = assemble(header, kept, footer: footer)
        return candidate if candidate.bytesize <= TELEGRAM_LIMIT

        break if kept.empty?

        kept.pop
      end

      assemble(header, [], footer: "… \\(#{bullets.size} more\\)")
    end
    private_class_method :truncate

    def assemble(header, bullets, footer: nil)
      lines = [header, ""]
      lines.concat(bullets)
      lines << footer if footer
      lines.join("\n")
    end
    private_class_method :assemble
  end
end
