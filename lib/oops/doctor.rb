require_relative "clipboard"
require_relative "gist"

module Oops
  # `oops doctor`: a `label: value` line per check, plus the multi-line
  # `oops on PATH` section (spec 7.8). Best effort: it never raises, whatever
  # state the environment is in.
  module Doctor
    def self.report(env:, config:, sessions_dir:, tty:, which: Clipboard::DEFAULT_WHICH,
                    program: $PROGRAM_NAME)
      Report.new(env: env, config: config, sessions_dir: sessions_dir, tty: tty, which: which,
                 program: program).to_s
    end

    # One run of the checks. It holds what every check reads, so the checks
    # take only their own arguments.
    class Report
      def initialize(env:, config:, sessions_dir:, tty:, which:, program:)
        @env = env
        @config = config
        @sessions_dir = sessions_dir
        @tty = tty
        @which = which
        @program = program
      end

      def to_s
        lines = []
        lines.concat(recording_lines)
        lines << shell_line
        lines.concat(path_lines)
        lines << clipboard_line
        lines << gist_line
        lines << "config: #{config_line}"
        lines << sessions_line
        lines << "ruby: #{RUBY_VERSION} (#{RUBY_PLATFORM})"
        lines.concat(warnings)
        "#{lines.map { |line| printable(line) }.join("\n")}\n"
      end

      private

      attr_reader :env, :config, :sessions_dir, :tty, :which, :program

      def recording_lines
        session = env["OOPS_SESSION"].to_s
        return ["recording: no"] if session.empty?

        lines = []
        state = File.file?(session) ? session : "#{session} - log file missing"
        lines << "recording: yes (#{state})"
        lines << terminal_line(env["OOPS_TTY"].to_s, tty.to_s)
        status = read_status(session)
        lines << "log writable: #{status == 'ok' ? 'yes' : 'no'} (#{status.empty? ? 'no status file' : status})"
        lines << "paused: #{File.exist?("#{session}.paused") ? 'yes' : 'no'}"
        lines
      end

      def terminal_line(recorded, here)
        return "this terminal: recorded" if !here.empty? && recorded == here

        "this terminal: not the recorded tty (this: #{here.empty? ? 'unknown' : here}, " \
          "recorded: #{recorded.empty? ? 'unknown' : recorded})"
      end

      def read_status(session)
        File.read("#{session}.status").scrub.strip
      rescue SystemCallError, IOError
        ""
      end

      # The values come from the environment, the config and files on disk, so
      # a control character in one is shown as \e, \n and so on; an escape
      # sequence would otherwise act on the terminal.
      def printable(line)
        line.scrub.gsub(/[[:cntrl:]]/) { |char| char.dump[1..-2] }
      end

      def shell_line
        shell = loaded_shell
        shell = "unknown" if shell.empty?
        version = shell_version
        hooks = env["__OOPS_SEQ"].to_s.empty? ? "missing" : "installed"
        "shell: #{[shell, version].compact.join(' ')}, hooks: #{hooks}"
      end

      # Every executable `oops` on PATH in order, each file once; the one
      # running is marked. Paths only: running each one would start Ruby
      # every time.
      def path_lines
        found = oops_on_path
        return ["oops on PATH: none found"] if found.empty?

        ["oops on PATH:", *found.map { |p| "  #{shorten_home(p)}#{'   (this one)' if this_one?(p)}" }]
      rescue StandardError => e
        ["oops on PATH: unknown (#{e.message})"]
      end

      def oops_on_path
        seen = {}
        env["PATH"].to_s.split(File::PATH_SEPARATOR).filter_map do |dir|
          candidate = File.join(dir.empty? ? "." : dir, "oops")
          next unless File.file?(candidate) && File.executable?(candidate)

          key = existing_path(candidate)
          next if seen[key]

          seen[key] = true
          candidate
        end
      end

      def existing_path(path)
        File.realpath(path)
      end

      def this_one?(path)
        return false if program.to_s.empty? || program == "-"
        return true if File.expand_path(path) == File.expand_path(program)

        File.exist?(program) && existing_path(path) == existing_path(program)
      end

      def shorten_home(path)
        home = env["HOME"].to_s.empty? ? Dir.home : env["HOME"]
        return path if home.empty? || home == "/"

        path.start_with?("#{home}/") ? "~#{path[home.length..]}" : path
      end

      # The snippet exports the shell that loaded it; $SHELL is only the
      # login shell, which a tab may not be running (fish under a zsh login).
      def loaded_shell
        name = File.basename(env["__OOPS_SHELL"].to_s)
        name.empty? ? File.basename(env["SHELL"].to_s) : name
      end

      # Set by the init snippet: ZSH_VERSION, BASH_VERSION and fish's $version
      # are shell parameters, never in the environment of a child process.
      def shell_version
        version = env["__OOPS_SHELL_VERSION"].to_s
        version.empty? ? nil : version
      end

      def clipboard_line
        backend = Clipboard.detect(config.clipboard, env: env, which: which)
        "clipboard: #{backend.name}"
      rescue StandardError => e
        "clipboard: unknown (#{e.message})"
      end

      # Only whether --gist can run gh: `gh auth status` would contact GitHub,
      # and doctor stays fast and works offline.
      def gist_line
        version = Gist.version(env: env)
        "gist: gh #{version || '(version unknown)'}"
      rescue Gist::NotFound
        "gist: gh not found (needed for --gist: https://cli.github.com)"
      rescue StandardError => e
        "gist: unknown (#{e.message})"
      end

      def config_line
        path = Paths.config_file(env: env)
        state = if config.warnings.any? then config.warnings.join("; ")
                elsif File.file?(path) then "ok"
                else "missing"
                end
        "#{path} (#{state})"
      rescue StandardError => e
        "unknown (#{e.message})"
      end

      # Counts the session logs themselves, not their .status/.paused files.
      def sessions_line
        return "sessions: 0 logs, 0.0 MB" unless File.directory?(sessions_dir)

        logs = Dir.children(sessions_dir).map { |n| File.join(sessions_dir, n) }
                  .select { |f| f.end_with?(".jsonl") && File.file?(f) }
        bytes = logs.sum { |f| File.size(f) }
        "sessions: #{logs.size} #{logs.size == 1 ? 'log' : 'logs'}, #{format('%.1f', bytes / 1_048_576.0)} MB"
      rescue SystemCallError
        "sessions: unreadable"
      end

      def warnings
        loaded_shell.end_with?("bash") ? bash_warnings : []
      rescue StandardError
        []
      end

      def bash_warnings
        home = env["HOME"].to_s.empty? ? Dir.home : env["HOME"]
        rc = File.join(home, ".bashrc")
        return [] unless File.file?(rc)

        lines = after_init_line(File.read(rc).force_encoding(Encoding::UTF_8).scrub)
        out = []
        if lines.any? { |l| sets_debug_trap?(l) }
          out << "warning: ~/.bashrc sets a DEBUG trap, which can replace the oops hook; " \
                 "set it before the oops init line or chain it"
        end
        if lines.any? { |l| l.match?(/\A(export\s+)?PROMPT_COMMAND=["']?(?!.*PROMPT_COMMAND)/) }
          out << "warning: ~/.bashrc assigns PROMPT_COMMAND without appending; " \
                 "this can drop the oops hook if it runs after the oops init line"
        end
        out
      rescue SystemCallError, IOError
        []
      end

      # The rc lines after the `oops init bash` line, without comments. Settings
      # made before that line are taken over by the snippet, so only later ones
      # can drop the hooks; without an init line there is nothing to check.
      def after_init_line(text)
        lines = text.lines.map { |l| l.strip.sub(/(?:\A|\s+)#.*\z/, "") }
        init = lines.index { |l| l.match?(/oops['"]?\s+init\s+bash\b/) }
        init ? lines.drop(init + 1) : []
      end

      # `trap ... DEBUG` that sets a trap; `trap - DEBUG` (reset), `trap -p`
      # and `trap -l` do not.
      def sets_debug_trap?(line)
        args = line[/\Atrap\s+(.*)/, 1]
        return false if args.nil? || args.match?(/\A-(?:[pl]\b|\s|\z)/)

        args.match?(/\bDEBUG\b/)
      end
    end
    private_constant :Report
  end
end
