# frozen_string_literal: true

require "fileutils"
require "date"

module Shipped
  # Flat markdown storage, one file per day under DEFAULT_STORE.
  # Entries are appended as `- HH:MM  text` lines so the files double as
  # human-readable journals.
  class Store
    def initialize(root)
      @root = root
      FileUtils.mkdir_p(@root)
    end

    def append(time, text)
      path = path_for(time.to_date)
      File.open(path, "a") do |f|
        f.puts "- #{time.strftime("%H:%M")}  #{text}"
      end
    end

    def entries_since(scope)
      since_date = case scope
                   when :today then Date.today
                   when :week  then Date.today - 7
                   when :month then Date.today - 30
                   else Date.today
                   end
      Dir.glob(File.join(@root, "*.md")).sort.flat_map do |f|
        date = Date.parse(File.basename(f, ".md"))
        next [] if date < since_date
        File.readlines(f, chomp: true).map { |line| [date, line] }
      end
    end

    private

    def path_for(date)
      File.join(@root, "#{date}.md")
    end
  end
end
