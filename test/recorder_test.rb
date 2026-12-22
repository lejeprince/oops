require "test_helper"
require "pty"

# Lets a test make PTY.open fail without redefining it (which warns).
module FailingPtyOpen
  def open(*, &)
    raise Errno::ENXIO, "no pty" if Thread.current[:oops_fail_pty_open]

    super
  end
end
PTY.singleton_class.prepend(FailingPtyOpen)

class RecorderTest < Minitest::Test
  FailingLog = Struct.new(:calls) do
    def append(_record)
      self.calls += 1
      raise Errno::ENOSPC, "disk full"
    end
  end

  def marked(seq, cmd, output, exit_status)
    start = Oops::Marker.start(seq: seq, started_at: 1, cwd: "/", cmd: cmd)
    "#{start}#{output}#{Oops::Marker.end(seq: seq, exit: exit_status)}"
  end

  def test_filter_with_failing_log_still_forwards_output
    errors = []
    log = FailingLog.new(0)
    filter = Oops::Recorder::OutputFilter.new(log: log, on_error: errors.method(:push))
    assert_equal "a\nb\n", filter.feed("a\n#{marked(1, 'x', "b\n", 0)}")
    assert_equal "c\n", filter.feed(marked(2, "y", "c\n", 1))
    assert_equal 1, log.calls
    assert_equal ["No space left on device - disk full"], errors
  end

  def test_filter_appends_records_to_the_log
    records = []
    log = Object.new
    log.define_singleton_method(:append) { |r| records << r }
    filter = Oops::Recorder::OutputFilter.new(log: log, on_error: ->(m) { flunk m })
    assert_equal "out\n", filter.feed(marked(3, "make", "out\n", 2))
    assert_equal([[3, "make", 2, "out\n"]], records.map { [_1.seq, _1.cmd, _1.exit, _1.output] })
  end

  def test_filter_forwards_raw_bytes_once_the_parser_fails
    errors = []
    filter = Oops::Recorder::OutputFilter.new(log: nil, on_error: errors.method(:push))
    filter.instance_variable_get(:@parser).define_singleton_method(:feed) { |_| raise "bug" }
    assert_equal "one\e_oops;pause\e\\", filter.feed("one\e_oops;pause\e\\")
    assert_equal "two", filter.feed("two")
    assert_equal "", filter.finish
    assert_equal ["stream parser failed: RuntimeError: bug"], errors
  end

  def test_filter_honours_pause_only_when_the_pause_flag_exists
    Dir.mktmpdir do |dir|
      log = Oops::SessionLog.new(File.join(dir, "s.jsonl"))
      filter = Oops::Recorder::OutputFilter.new(log: log, on_error: ->(m) { flunk m })
      filter.feed("#{Oops::Marker.pause}#{marked(1, 'spoofed', "a\n", 0)}")
      assert_equal [1], log.last(5).map(&:seq), "a pause marker in program output is ignored"
      log.pause!
      filter.feed("#{Oops::Marker.pause}#{marked(2, 'secret', "b\n", 0)}")
      filter.feed(Oops::Marker.resume)
      filter.feed(marked(3, "still paused", "c\n", 0))
      log.resume!
      filter.feed("#{Oops::Marker.resume}#{marked(4, 'back', "d\n", 0)}")
      assert_equal [1, 4], log.last(5).map(&:seq)
    end
  end

  def test_finish_returns_held_bytes
    filter = Oops::Recorder::OutputFilter.new(log: nil, on_error: ->(m) { flunk m })
    assert_equal "x", filter.feed("x\e_oo")
    assert_equal "\e_oo", filter.finish
  end

  # --- the output of a command that is still running ---

  # A filter on a real log with a clock the test moves.
  def with_running_filter(max_bytes: 1_048_576)
    Dir.mktmpdir do |dir|
      @now = 0.0
      log = Oops::SessionLog.new(File.join(dir, "20261222-100000-#{Process.pid}.jsonl"))
      filter = Oops::Recorder::OutputFilter.new(log: log, on_error: ->(m) { flunk m }, max_bytes: max_bytes,
                                                clock: -> { @now })
      yield filter, log, "#{log.path}.running"
    end
  end

  def open_marker(seq, cmd = "server") = Oops::Marker.start(seq: seq, started_at: 1, cwd: "/", cmd: cmd)
  def end_marker(seq) = Oops::Marker.end(seq: seq, exit: 0)

  def tick(filter, time, bytes = nil)
    @now = time
    filter.feed(bytes) if bytes
    filter.save_running
  end

  def test_running_output_is_saved_at_most_once_a_second
    with_running_filter do |filter, log, file|
      tick(filter, 0.0, "#{open_marker(1)}a\n")
      tick(filter, 0.9, "b\n")
      refute File.exist?(file), "nothing is written in the first second"
      tick(filter, 1.0)
      assert_equal "a\nb\n", log.running.first.output
      tick(filter, 1.9, "c\n")
      assert_equal "a\nb\n", log.running.first.output
      tick(filter, 2.0)
      assert_equal "a\nb\nc\n", log.running.first.output, "the last output is saved after it stops"
    end
  end

  def test_the_default_clock_also_waits_a_second_before_the_first_write
    with_running_filter do |_filter, log, file|
      filter = Oops::Recorder::OutputFilter.new(log: log, on_error: ->(m) { flunk m })
      filter.feed("#{open_marker(1)}a\n")
      2.times { filter.save_running }
      refute File.exist?(file)
    end
  end

  def test_running_output_is_not_rewritten_without_new_output
    with_running_filter do |filter, _log, file|
      tick(filter, 0.0, "#{open_marker(1, 'vim')}a\n\e[?1049h")
      tick(filter, 1.0)
      inode = File.stat(file).ino
      File.utime(Time.at(5), Time.at(5), file)
      tick(filter, 5.0)
      tick(filter, 9.0, "full-screen redraw")
      assert_equal [inode, Time.at(5)], [File.stat(file).ino, File.mtime(file)]
    end
  end

  def test_a_command_without_output_or_shorter_than_a_second_leaves_no_file
    with_running_filter do |filter, _log, file|
      tick(filter, 0.0, open_marker(1))
      tick(filter, 9.0)
      refute File.exist?(file)
      tick(filter, 9.1, "#{end_marker(1)}#{open_marker(2)}x\n")
      tick(filter, 9.9, "#{end_marker(2)}#{open_marker(3)}y\n")
      tick(filter, 10.5)
      refute File.exist?(file), "each command starts its own second"
    end
  end

  def test_running_output_is_capped_while_the_finished_record_is_not
    with_running_filter do |filter, log, _file|
      tick(filter, 0.0, "#{open_marker(1)}#{'a' * 300_000}")
      tick(filter, 1.0)
      assert_equal [262_144, 37_856], [log.running.first.output.bytesize, log.running.first.dropped_bytes]
      tick(filter, 1.5, end_marker(1))
      assert_equal [300_000, 0], [log.last(1).first.output.bytesize, log.last(1).first.dropped_bytes]
    end
  end

  def test_the_running_file_goes_away_after_the_command_is_logged
    with_running_filter do |filter, log, file|
      tick(filter, 0.0, "#{open_marker(1)}a\n")
      tick(filter, 1.0)
      present = nil
      log.define_singleton_method(:append) do |record, **|
        present = File.exist?(file)
        super(record)
      end
      filter.feed(end_marker(1))
      assert present, "the log is written before the file is deleted"
      refute File.exist?(file)
    end
  end

  def test_the_running_file_goes_away_on_pause_and_at_the_end
    with_running_filter do |filter, log, file|
      tick(filter, 0.0, "#{open_marker(1)}a\n")
      tick(filter, 1.0)
      log.pause!
      tick(filter, 1.1, "#{Oops::Marker.pause}secret")
      refute File.exist?(file)
      tick(filter, 5.0, "#{open_marker(2)}secret")
      tick(filter, 9.0)
      refute File.exist?(file)
      log.resume!
      tick(filter, 10.0, "#{Oops::Marker.resume}#{open_marker(3)}b\n")
      tick(filter, 11.0)
      assert File.exist?(file)
      filter.finish
      refute File.exist?(file)
    end
  end

  def test_drop_running_deletes_the_file_of_an_open_command
    with_running_filter do |filter, _log, file|
      tick(filter, 0.0, "#{open_marker(1)}a\n")
      tick(filter, 1.0)
      filter.drop_running
      refute File.exist?(file)
    end
  end

  def test_a_failed_running_write_is_silent_and_retried_for_the_next_command
    with_running_filter do |filter, log, file|
      writes = 0
      broken = true
      log.define_singleton_method(:write_running) do |record|
        writes += 1
        raise Errno::ENOSPC if broken

        super(record)
      end
      tick(filter, 0.0, "#{open_marker(1)}a\n")
      tick(filter, 1.0)
      assert_equal "b\n", filter.feed("b\n")
      tick(filter, 5.0)
      assert_equal 1, writes
      broken = false
      tick(filter, 6.0, "#{end_marker(1)}#{open_marker(2)}c\n")
      assert_equal "a\nb\n", log.last(1).first.output
      tick(filter, 7.0)
      assert File.exist?(file)
    end
  end

  def test_the_running_file_goes_away_when_logging_or_parsing_fails
    { append: Errno::ENOSPC, feed: RuntimeError }.each do |method, error|
      with_running_filter do |filter, log, file|
        errors = []
        filter.instance_variable_set(:@on_error, errors.method(:push))
        tick(filter, 0.0, "#{open_marker(1)}a\n")
        tick(filter, 1.0)
        target = method == :append ? log : filter.instance_variable_get(:@parser)
        target.define_singleton_method(method) { |*| raise error }
        tick(filter, 2.0, "x#{end_marker(1)}#{open_marker(2)}y\n")
        tick(filter, 9.0)
        refute File.exist?(file), method.to_s
        assert_equal 1, errors.size
      end
    end
  end

  def test_save_running_without_a_log_does_nothing
    filter = Oops::Recorder::OutputFilter.new(log: nil, on_error: ->(m) { flunk m }, clock: -> { @now })
    tick(filter, 0.0, "#{open_marker(1)}a\n")
    tick(filter, 5.0)
    filter.drop_running
  end

  def with_recorder(env: {}, stdin: StringIO.new)
    Dir.mktmpdir do |dir|
      err = StringIO.new
      rec = Oops::Recorder.new(%w[sh -i], env: { "XDG_STATE_HOME" => dir }.merge(env), stdin: stdin,
                                          stdout: StringIO.new, stderr: err)
      execs = []
      rec.define_singleton_method(:exec_shell) do |extra|
        execs << extra
        0
      end
      yield rec, execs, err, dir
    end
  end

  def test_same_tty_as_oops_tty_execs_the_shell_directly
    _master, slave = PTY.open
    with_recorder(env: { "OOPS_TTY" => slave.path }, stdin: slave) do |rec, execs, _err, dir|
      assert_equal 0, rec.run
      assert_equal [{}], execs
      refute Dir.exist?("#{dir}/oops"), "no session must be created"
    end
  end

  def test_pty_failure_execs_the_shell_with_recording_disabled
    with_recorder do |rec, execs, err, dir|
      begin
        Thread.current[:oops_fail_pty_open] = true
        assert_equal 0, rec.run
      ensure
        Thread.current[:oops_fail_pty_open] = nil
      end
      assert_equal [{ "OOPS_DISABLE" => "1" }], execs
      assert_match(/\Aoops: recording disabled: .*no pty/, err.string)
      assert_empty Dir.glob("#{dir}/oops/sessions/*"), "the unused session log is removed"
    end
  end

  def test_unexpected_relay_error_warns_once_and_the_relay_goes_on
    err = StringIO.new
    stdin_r, stdin_w = IO.pipe
    rec = Oops::Recorder.new(%w[sh], env: {}, stdin: stdin_r, stdout: StringIO.new, stderr: err)
    output_r, output_w = IO.pipe
    wake_r, wake_w = IO.pipe
    output_w.write("x") # keeps the fake pty readable
    pid = Process.spawn("true")
    { master: output_r, wake_r: wake_r, pid: pid,
      filter: Oops::Recorder::OutputFilter.new(log: nil, on_error: ->(m) { flunk m }) }.each do |k, v|
      rec.instance_variable_set(:"@#{k}", v)
    end
    calls = 0
    rec.define_singleton_method(:read_output) do
      calls += 1
      raise "boom" if calls <= 2

      @output_open = false
    end
    rec.send(:relay)
    assert_equal 3, calls
    assert_equal "oops: warning: unexpected relay error (RuntimeError: boom); continuing\n", err.string
  ensure
    Process.wait(pid) if pid && !rec.instance_variable_get(:@status)
    [stdin_r, stdin_w, output_r, output_w, wake_r, wake_w].each { |io| io&.close }
  end

  def test_stdin_hangup_on_a_terminal_hangs_up_the_shell
    stdin = Object.new
    stdin.define_singleton_method(:tty?) { true }
    stdin.define_singleton_method(:readpartial) { |_| raise Errno::EIO }
    rec = Oops::Recorder.new(%w[sh], env: {}, stdin: stdin, stdout: StringIO.new, stderr: StringIO.new)
    pid = Process.spawn("sleep", "10")
    rec.instance_variable_set(:@pid, pid)
    rec.instance_variable_set(:@input, +"".b)
    rec.send(:read_input)
    refute rec.instance_variable_get(:@stdin_open)
    assert_equal Signal.list["HUP"], Process.wait2(pid)[1].termsig
    pid = nil
  ensure
    begin
      Process.kill("KILL", pid) if pid
      Process.wait(pid) if pid
    rescue SystemCallError
      nil
    end
  end

  def test_shell_that_cannot_start_falls_back_to_exec
    Dir.mktmpdir do |dir|
      err = StringIO.new
      rec = Oops::Recorder.new(["/nonexistent/shell"], env: { "XDG_STATE_HOME" => dir }, stdin: StringIO.new,
                                                       stdout: StringIO.new, stderr: err)
      execs = []
      rec.define_singleton_method(:exec_shell) do |extra|
        execs << extra
        0
      end
      assert_equal 0, rec.run
      assert_equal [{ "OOPS_DISABLE" => "1" }], execs
      assert_match %r{oops: recording disabled: cannot run /nonexistent/shell}, err.string
    end
  end
end
