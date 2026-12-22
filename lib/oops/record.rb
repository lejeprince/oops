require "json"

module Oops
  # One captured command with its output, stored as a single JSON line.
  Record = Struct.new(:seq, :cmd, :cwd, :started_at, :ended_at, :exit, :output,
                      :dropped_bytes, :fullscreen, keyword_init: true) do
    def to_json_line
      h = to_h
      h[:cmd] = utf8_clean(cmd)
      h[:cwd] = utf8_clean(cwd)
      h[:output] = [output.to_s.b].pack("m0")
      "#{JSON.generate(h)}\n"
    end

    def utf8_clean(value)
      return nil if value.nil?

      value.to_s.dup.force_encoding(Encoding::UTF_8).scrub
    end

    # Output without escape sequences; the strip is skipped when there is none.
    def plain_output
      raw = output.to_s
      raw.include?("\e") ? Ansi.strip(raw.dup) : raw
    end
    private :utf8_clean, :plain_output

    # Whether the command line or the output contains text, ignoring case.
    # Colors are removed from the output first, so a word colored halfway
    # through still matches.
    def contains?(text)
      needle = text.downcase(:fold)
      [cmd, plain_output].any? { |s| utf8_clean(s).to_s.downcase(:fold).include?(needle) }
    end

    # SessionLog#last skips records without an exit status, so the only ones
    # that reach the user are commands that have not finished.
    def running? = exit.nil?

    # A shell restarted with exec counts from 1 again, so the number alone
    # does not tell two commands of a tab apart.
    def same_command?(other)
      seq == other.seq && started_at == other.started_at
    end

    def oops_self?
      cmd.to_s.match?(%r{\A\s*(\S*/)?oops(\s|\z)})
    end

    def self.from_json_line(line)
      h = JSON.parse(line)
      raise Record::ParseError, "record is not an object" unless h.is_a?(Hash)

      new(**h.slice(*members.map(&:to_s)).transform_keys(&:to_sym),
          output: h["output"].to_s.unpack1("m0"))
    rescue JSON::ParserError, ArgumentError => e
      raise Record::ParseError, e.message
    end
  end

  # Raised when a session log line cannot be decoded into a Record.
  class Record
    class ParseError < StandardError; end
  end
end
