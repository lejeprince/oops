require_relative "paths"

module Oops
  # User configuration loaded from a YAML file; problems become warnings.
  class Config
    KNOWN_KEYS = %w[replace secrets clipboard retention_days github_collapse_lines].freeze
    DEFAULT_RETENTION_DAYS = 7
    DEFAULT_GITHUB_COLLAPSE_LINES = 30

    attr_reader :replace, :secrets, :clipboard, :retention_days, :github_collapse_lines, :warnings

    def self.load(path = nil, env: ENV)
      new(path || Paths.config_file(env: env))
    end

    def initialize(path)
      @replace = {}
      @secrets = []
      @clipboard = "auto"
      @retention_days = DEFAULT_RETENTION_DAYS
      @github_collapse_lines = DEFAULT_GITHUB_COLLAPSE_LINES
      @warnings = []
      read(path)
    end

    private

    def read(path)
      return unless File.file?(path)

      # Loaded here, not at the top: most runs have no config file, and the
      # library takes about 5 ms to load.
      require "yaml"
      data = YAML.safe_load_file(path)
      return if data.nil?
      return @warnings << "could not parse #{path}: top level must be a mapping" unless data.is_a?(Hash)

      apply(data)
    rescue Psych::Exception, SystemCallError => e
      @warnings << "could not parse #{path}: #{e.message}"
    end

    def apply(data)
      (data.keys.map(&:to_s) - KNOWN_KEYS).each { |k| @warnings << unknown_key(k) }
      apply_replace(data["replace"]) if data.key?("replace")
      apply_secrets(data["secrets"]) if data.key?("secrets")
      apply_clipboard(data["clipboard"]) if data.key?("clipboard")
      apply_retention_days(data["retention_days"]) if data.key?("retention_days")
      apply_github_collapse_lines(data["github_collapse_lines"]) if data.key?("github_collapse_lines")
    end

    def unknown_key(key)
      require "did_you_mean"
      guess = DidYouMean::SpellChecker.new(dictionary: KNOWN_KEYS).correct(key).first
      guess ? "unknown key: #{key} (did you mean #{guess}?)" : "unknown key: #{key}"
    end

    # YAML reads `clipboard: true` (or false) as a boolean; as a command it
    # would run `sh -c true` and copy nothing, so both mean auto.
    def apply_clipboard(value)
      text = value.to_s.strip
      @clipboard = text.empty? || %w[true false].include?(text) ? "auto" : value.to_s
    end

    # false keeps closed tabs' logs until the size cap removes them.
    def apply_retention_days(value)
      return @retention_days = nil if value == false
      return @retention_days = value if value.is_a?(Integer) && value >= 1

      @warnings << "retention_days must be a whole number of days (at least 1) or false; " \
                   "using #{DEFAULT_RETENTION_DAYS}"
    end

    # false never folds; 0 folds any output that has lines.
    def apply_github_collapse_lines(value)
      return @github_collapse_lines = nil if value == false
      return @github_collapse_lines = value if value.is_a?(Integer) && value >= 0

      @warnings << "github_collapse_lines must be a whole number (at least 0) or false; " \
                   "using #{DEFAULT_GITHUB_COLLAPSE_LINES}"
    end

    def apply_replace(value)
      return @warnings << "replace must be a mapping; ignored" unless value.is_a?(Hash)

      # Replacing empty text would put the value between every two characters,
      # so an empty key is left out with a warning, like a blank secret
      # pattern. A ~ key is nil, which to_s also turns into "".
      pairs = []
      value.each do |k, v|
        next @warnings << "blank replace key ignored" if k.to_s.empty?

        pairs << [k.to_s, v.to_s]
      end
      @replace = pairs.sort_by { |k, _| -k.length }.to_h
    end

    def apply_secrets(value)
      return @warnings << "secrets must be a list; ignored" unless value.is_a?(Array)

      value.each do |src|
        next @warnings << "blank secret pattern ignored" if src.to_s.strip.empty?

        regexp = Regexp.new(src.to_s)
        # A pattern that matches empty text masks the gap between every two
        # characters, so it is almost always a typo (* for +).
        next @warnings << "secret pattern #{src.to_s.inspect} matches empty text; ignored" if regexp.match?("")

        @secrets << regexp
      rescue RegexpError => e
        @warnings << "invalid secret pattern #{src.inspect}: #{e.message}"
      end
    end
  end
end
