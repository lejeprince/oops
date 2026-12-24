require "test_helper"
require "pty"

class DoctorTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @env = { "HOME" => @dir, "SHELL" => "/bin/zsh", "__OOPS_SHELL_VERSION" => "5.9",
             "XDG_CONFIG_HOME" => File.join(@dir, "c") }
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def report(env = @env, config: Oops::Config.new(File.join(@dir, "none.yml")), tty: "/dev/ttys001",
             program: $PROGRAM_NAME)
    Oops::Doctor.report(env: env, config: config, sessions_dir: File.join(@dir, "s"), tty: tty,
                        which: ->(c) { c == "pbcopy" }, program: program)
  end

  def test_reports_not_recording_when_env_missing
    out = report
    assert_includes out, "recording: no\n"
    assert_includes out, "shell: zsh 5.9, hooks: missing\n"
    assert_includes out, "sessions: 0 logs, 0.0 MB\n"
    assert_match(/^ruby: #{Regexp.escape(RUBY_VERSION)} /, out)
    assert_match(/^config: .*config.yml \(missing\)$/, out)
  end

  # A real tab has ZSH_VERSION only as a shell parameter, so it never reaches
  # oops doctor; only the variable the snippet exports does.
  def test_shell_version_comes_from_the_snippet_not_the_shell_parameter
    env = @env.except("__OOPS_SHELL_VERSION").merge("ZSH_VERSION" => "5.9")
    assert_includes report(env), "shell: zsh, hooks: missing\n"
  end

  # $SHELL is the login shell; a tab running fish under a zsh login shell
  # still loads the fish snippet, which exports the shell it loaded under.
  def test_shell_comes_from_the_snippet_not_the_login_shell
    env = @env.merge("__OOPS_SHELL" => "fish", "__OOPS_SHELL_VERSION" => "4.1")
    assert_includes report(env), "shell: fish 4.1, hooks: missing\n"
  end

  def fake_gh(script)
    bin = File.join(@dir, "bin")
    FileUtils.mkdir_p(bin)
    File.write(File.join(bin, "gh"), "#!/bin/sh\n#{script}\n")
    File.chmod(0o755, File.join(bin, "gh"))
    @env.merge("PATH" => bin)
  end

  def test_reports_the_gh_version_for_gist
    env = fake_gh("echo 'gh version 2.103.3 (2026-11-30)'; echo 'https://github.com/cli/cli/releases/tag/v2.103.3'")
    assert_includes report(env), "gist: gh 2.103.3\n"
  end

  # PATH holds only the temporary directory: CI runners have a real gh in /usr/bin.
  def test_reports_a_missing_gh_for_gist
    assert_includes report(@env.merge("PATH" => @dir)),
                    "gist: gh not found (needed for --gist: https://cli.github.com)\n"
  end

  def test_reports_a_gh_that_fails_or_prints_no_version
    assert_includes report(fake_gh("exit 1")), "gist: gh (version unknown)\n"
    assert_includes report(fake_gh("echo hello")), "gist: gh (version unknown)\n"
  end

  # The interpreter named on the #! line can't be run, so starting gh fails
  # with EACCES rather than ENOENT.
  def test_reports_a_gh_that_cannot_be_started
    interpreter = File.join(@dir, "not-executable")
    File.write(interpreter, "")
    File.chmod(0o644, interpreter)
    env = fake_gh("exit 0")
    File.write(File.join(@dir, "bin", "gh"), "#!#{interpreter}\n")
    assert_match(/^gist: unknown \(gh: Permission denied.*\)$/, report(env))
  end

  def fake_oops(dir)
    FileUtils.mkdir_p(dir)
    path = File.join(dir, "oops")
    File.write(path, "#!/bin/sh\n")
    File.chmod(0o755, path)
    path
  end

  def test_lists_every_oops_on_path_once_and_marks_this_one
    one = fake_oops(File.join(@dir, "bin1"))
    two = fake_oops(File.join(@dir, "bin2"))
    not_executable = File.join(@dir, "bin3")
    FileUtils.mkdir_p(not_executable)
    File.write(File.join(not_executable, "oops"), "#!/bin/sh\n")
    env = @env.merge("PATH" => [File.dirname(one), File.dirname(two), not_executable, File.dirname(one)].join(File::PATH_SEPARATOR))

    out = report(env, program: one)

    assert_includes out, "oops on PATH:\n  ~/bin1/oops   (this one)\n  ~/bin2/oops\n"
    refute_includes out, "~/bin3/oops"
  end

  def test_reports_no_oops_on_path_when_there_is_none
    assert_includes report(@env.merge("PATH" => @dir)), "oops on PATH: none found\n"
  end

  def test_no_oops_on_path_entry_is_marked_when_the_program_is_unknown
    one = fake_oops(File.join(@dir, "bin1"))
    env = @env.merge("PATH" => File.dirname(one))

    out = report(env, program: "")

    assert_includes out, "oops on PATH:\n  ~/bin1/oops\n"
    refute_includes out, "(this one)"
    refute_includes report(env, program: "-"), "(this one)"
  end

  # Best effort like the other lines: a PATH that cannot even be read is
  # reported, not raised.
  def test_path_listing_failure_is_reported_not_raised
    values = @env
    env = Object.new
    env.define_singleton_method(:[]) do |key|
      raise "boom" if key == "PATH"

      values[key]
    end

    assert_includes report(env), "oops on PATH: unknown (boom)\n"
  end

  def test_symlinked_duplicate_of_oops_is_listed_once
    one = fake_oops(File.join(@dir, "bin1"))
    linkdir = File.join(@dir, "bin2")
    FileUtils.mkdir_p(linkdir)
    File.symlink(one, File.join(linkdir, "oops"))
    env = @env.merge("PATH" => [File.dirname(one), linkdir].join(File::PATH_SEPARATOR))

    out = report(env, program: one)

    assert_includes out, "oops on PATH:\n  ~/bin1/oops   (this one)\n"
    refute_includes out, "~/bin2/oops"
  end

  def test_reports_recording_paused_and_sizes
    sd = File.join(@dir, "s")
    FileUtils.mkdir_p(sd)
    log = File.join(sd, "a.jsonl")
    File.write(log, "x" * 1_048_576)
    File.write("#{log}.status", "ok")
    File.write("#{log}.paused", "")
    env = @env.merge("OOPS_SESSION" => log, "OOPS_TTY" => "/dev/ttys001", "__OOPS_SEQ" => "3")
    out = report(env)
    assert_includes out, "recording: yes (#{log})\n"
    assert_includes out, "this terminal: recorded\n"
    assert_includes out, "log writable: yes (ok)\n"
    assert_includes out, "paused: yes\n"
    assert_includes out, "hooks: installed"
    assert_includes out, "sessions: 1 log, 1.0 MB\n", "sidecar files are not counted"
  end

  def test_reports_log_error_from_status_file
    log = File.join(@dir, "b.jsonl")
    File.write(log, "")
    File.write("#{log}.status", "log-error: disk full")
    out = report(@env.merge("OOPS_SESSION" => log))
    assert_includes out, "log writable: no (log-error: disk full)\n"
    assert_includes out, "paused: no\n"
  end

  # The status file, the config and the environment can hold any bytes; an
  # escape sequence in one must not reach the terminal.
  def test_control_characters_in_values_are_shown_escaped
    log = File.join(@dir, "c.jsonl")
    File.write(log, "")
    File.write("#{log}.status", "log-error: \e]0;title\a\nnext")
    path = File.join(@dir, "c.yml")
    File.write(path, %(clipboard: "\\e[31mmycopy"\n"\\e[2Jkey": 1\n))
    out = report(@env.merge("OOPS_SESSION" => log, "__OOPS_SHELL_VERSION" => "5.9\e[0m"),
                 config: Oops::Config.new(path))
    assert_includes out, "log writable: no (log-error: \\e]0;title\\a\\nnext)\n"
    assert_includes out, "clipboard: \\e[31mmycopy\n"
    assert_includes out, "(unknown key: \\e[2Jkey)\n"
    assert_includes out, "shell: zsh 5.9\\e[0m, hooks: missing\n"
    refute_match(/[\e\a]/, out)
  end

  def test_c1_control_characters_and_invalid_utf8_are_shown_escaped
    log = File.join(@dir, "d.jsonl")
    File.write(log, "")
    File.binwrite("#{log}.status", "log-error: \u009B31m \xFF".b)
    out = report(@env.merge("OOPS_SESSION" => log))
    assert_includes out, "log writable: no (log-error: \\u009B31m \uFFFD)\n"
  end

  def test_tolerates_missing_session_file
    out = report(@env.merge("OOPS_SESSION" => File.join(@dir, "gone.jsonl")))
    assert_includes out, "log file missing"
    assert_includes out, "log writable: no"
  end

  def test_clipboard_true_is_auto_without_a_warning
    path = File.join(@dir, "c.yml")
    File.write(path, "clipboard: true\n")
    out = report(config: Oops::Config.new(path))
    refute_includes out, "clipboard: true"
    refute_includes out, "warning"
  end

  def bash_report(bashrc)
    File.write(File.join(@dir, ".bashrc"), bashrc)
    report(@env.merge("SHELL" => "/bin/bash"))
  end

  INIT = %(eval "$(oops init bash)"\n).freeze

  def test_warns_about_bashrc_debug_trap_and_prompt_command_after_the_init_line
    out = bash_report("#{INIT}trap 'x' DEBUG\nPROMPT_COMMAND='y'\n")
    assert_includes out, "DEBUG trap"
    assert_includes out, "PROMPT_COMMAND without appending"
    out = bash_report("eval \"$('/opt/oops/exe/oops' init bash)\"\nexport PROMPT_COMMAND=y\n")
    assert_includes out, "PROMPT_COMMAND without appending"
  end

  def test_no_bash_warnings_before_the_init_line_or_without_one
    refute_includes bash_report("trap 'x' DEBUG\nPROMPT_COMMAND='y'\n#{INIT}"), "warning"
    refute_includes bash_report("trap 'x' DEBUG\nPROMPT_COMMAND='y'\n"), "warning"
  end

  def test_bash_warnings_follow_the_loaded_shell_not_the_login_shell
    File.write(File.join(@dir, ".bashrc"), "#{INIT}trap 'x' DEBUG\n")

    out = report(@env.merge("SHELL" => "/bin/zsh", "__OOPS_SHELL" => "bash"))
    assert_includes out, "DEBUG trap"

    out = report(@env.merge("SHELL" => "/bin/bash", "__OOPS_SHELL" => "fish"))
    refute_includes out, "warning"
  end

  def test_debug_trap_resets_listings_and_comments_are_not_warned_about
    rc = "#{INIT}trap - DEBUG\ntrap -p DEBUG\ntrap -l\ntrap 'cleanup' EXIT # not DEBUG\n# trap x DEBUG\n"
    refute_includes bash_report(rc), "warning"
  end

  def test_appending_prompt_command_is_fine
    refute_includes bash_report("#{INIT}PROMPT_COMMAND=\"$PROMPT_COMMAND; y\"\n"), "warning"
  end

  # A config whose methods raise, to reach the best-effort rescues.
  BrokenConfig = Struct.new(:error) do
    def clipboard = raise(error)
    def warnings = raise(error)
  end

  def test_a_failing_check_is_reported_and_the_rest_still_runs
    out = report(config: BrokenConfig.new(RuntimeError.new("boom")))
    assert_includes out, "clipboard: unknown (boom)\n"
    assert_includes out, "config: unknown (boom)\n"
    assert_match(/^ruby: /, out)
  end

  def test_unreadable_sessions_dir_and_bashrc_do_not_raise
    skip "root ignores file permissions" if Process.uid.zero?
    sd = File.join(@dir, "s")
    FileUtils.mkdir_p(sd)
    rc = File.join(@dir, ".bashrc")
    File.write(rc, "#{INIT}trap 'x' DEBUG\n")
    File.chmod(0o000, sd)
    File.chmod(0o000, rc)
    out = report(@env.merge("SHELL" => "/bin/bash"))
    assert_includes out, "sessions: unreadable\n"
    refute_includes out, "warning"
  ensure
    File.chmod(0o700, sd) if sd && File.exist?(sd)
    File.chmod(0o600, rc) if rc && File.exist?(rc)
  end

  def test_bash_warnings_never_raise
    out = report(@env.merge("SHELL" => "/bin/bash", "HOME" => 1))
    refute_includes out, "warning"
    assert_match(/^ruby: /, out)
  end

  def test_not_the_recorded_tty_names_both_ttys
    log = File.join(@dir, "b.jsonl")
    File.write(log, "")
    out = report(@env.merge("OOPS_SESSION" => log, "OOPS_TTY" => "/dev/ttys001"), tty: "/dev/ttys009")
    assert_includes out, "this terminal: not the recorded tty (this: /dev/ttys009, recorded: /dev/ttys001)\n"
    out = report(@env.merge("OOPS_SESSION" => log, "OOPS_TTY" => "/dev/ttys001"), tty: nil)
    assert_includes out, "this terminal: not the recorded tty (this: unknown, recorded: /dev/ttys001)\n"
  end

  def test_cli_doctor_on_the_recorded_pty_reports_recorded
    master, slave = PTY.open
    log = File.join(@dir, "b.jsonl")
    File.write(log, "")
    out = StringIO.new
    env = @env.merge("OOPS_SESSION" => log, "OOPS_TTY" => slave.path, "XDG_STATE_HOME" => File.join(@dir, "st"))
    assert_equal 0, Oops::CLI.run(["doctor"], env: env, stdin: slave, stdout: out, stderr: StringIO.new)
    assert_includes out.string, "this terminal: recorded\n"
  ensure
    slave&.close
    master&.close
  end

  def test_cli_doctor_exits_zero_and_prints
    out = StringIO.new
    status = Oops::CLI.run(["doctor"], env: @env, stdout: out, stderr: StringIO.new)
    assert_equal 0, status
    assert_includes out.string, "recording: no"
  end
end
