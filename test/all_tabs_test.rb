require "test_helper"
require "tmpdir"

class AllTabsTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def rec(seq, ended, cmd: "c#{ended}", exit: 0, out: "o")
    Oops::Record.new(seq: seq, cmd: cmd, cwd: "/", started_at: ended, ended_at: ended, exit: exit,
                     output: out.b, dropped_bytes: 0, fullscreen: false)
  end

  # Writes records to a log whose name sorts by name_stamp.
  def log(name_stamp, *records)
    path = File.join(@dir, "20261201-#{name_stamp}-#{100 + (name_stamp.to_i % 100)}.jsonl")
    session = Oops::SessionLog.new(path)
    records.each { |r| session.append(r) }
    path
  end

  def all_tabs = Oops::AllTabs.new(@dir)

  def test_merges_logs_by_end_time_and_returns_oldest_first
    log("100000", rec(1, 10), rec(2, 30))
    log("110000", rec(1, 20), rec(2, 40))
    assert_equal [30, 40], all_tabs.last(2).map(&:ended_at)
    assert_equal [10, 20, 30, 40], all_tabs.last(9).map(&:ended_at)
  end

  def test_err_and_grep_filter_before_counting
    log("100000", rec(1, 10, exit: 1), rec(2, 30))
    log("110000", rec(1, 20, cmd: "make", exit: 2), rec(2, 40))
    assert_equal [10, 20], all_tabs.last(5, failed_only: true).map(&:ended_at)
    assert_equal ["make"], all_tabs.last(5, containing: "MAKE").map(&:cmd)
  end

  def test_skips_running_and_oops_records
    log("100000", rec(1, 10))
    log("110000", rec(1, 40), rec(2, 45, cmd: "oops err"), rec(3, 50, exit: nil))
    assert_equal [40], all_tabs.last(1).map(&:ended_at)
  end

  def test_same_end_time_orders_by_log_name_then_seq
    log("110000", rec(1, 10, cmd: "b1"))
    log("100000", rec(1, 10, cmd: "a1"), rec(2, 10, cmd: "a2"))
    assert_equal %w[a1 a2 b1], all_tabs.last(3).map(&:cmd)
    assert_equal %w[a2 b1], all_tabs.last(2).map(&:cmd)
  end

  def test_ignores_other_files_and_unreadable_lines
    path = log("100000", rec(1, 10))
    File.open(path, "a") { |f| f.write("not json\n") }
    File.write(File.join(@dir, "notes.txt"), "x")
    File.write("#{path}.trim", rec(1, 99).to_json_line)
    assert_equal [10], all_tabs.last(5).map(&:ended_at)
  end

  def test_missing_directory_gives_nothing
    assert_equal [], Oops::AllTabs.new(File.join(@dir, "nope")).last(1)
  end

  def test_a_log_that_cannot_be_read_is_skipped
    log("100000", rec(1, 10))
    File.chmod(0o000, log("110000", rec(1, 20)))
    assert_equal [10], all_tabs.last(5).map(&:ended_at)
  end

  # Another open tab: its log is named after a live process.
  def open_tab(stamp, *records, running: nil, output_at: nil)
    path = File.join(@dir, "20261201-#{stamp}-#{Process.pid}.jsonl")
    session = Oops::SessionLog.new(path)
    File.write(path, "")
    records.each { |r| session.append(r) }
    if running
      session.write_running(running)
      File.utime(output_at, output_at, "#{path}.running") if output_at
    end
    path
  end

  def unfinished(seq, started, cmd: "server", out: "ERROR\n")
    rec(seq, nil, cmd: cmd, exit: nil, out: out).tap { |r| r.started_at = started }
  end

  def test_running_commands_are_listed_only_when_asked_for
    open_tab("120000", rec(1, 10), running: unfinished(2, 20))
    assert_equal ["c10"], all_tabs.last(5).map(&:cmd)
    assert_equal %w[c10 server], all_tabs.last(5, running: true).map(&:cmd)
    assert_equal ["server"], all_tabs.last(1, running: true).map(&:cmd)
  end

  def test_running_commands_are_ordered_by_their_last_output
    now = Time.now
    log("100000", rec(1, now.to_i - 50), rec(2, now.to_i + 50, cmd: "newest"))
    open_tab("120000", running: unfinished(1, 1), output_at: now)
    assert_equal ["c#{now.to_i - 50}", "server", "newest"], all_tabs.last(5, running: true).map(&:cmd)
  end

  def test_running_commands_are_filtered_like_finished_ones
    open_tab("120000", running: unfinished(1, 1))
    open_tab("130000", running: unfinished(1, 1, cmd: "oops pick --all-tabs"))
    assert_equal ["server"], all_tabs.last(5, running: true).map(&:cmd)
    assert_equal ["server"], all_tabs.last(5, running: true, containing: "error").map(&:cmd)
    assert_empty all_tabs.last(5, running: true, containing: "zzz")
  end

  def test_the_running_command_of_this_tab_is_left_out
    own = open_tab("120000", rec(1, 10), running: unfinished(2, 20))
    tabs = Oops::AllTabs.new(@dir, own_log: "/another/spelling/#{File.basename(own)}")
    assert_equal ["c10"], tabs.last(5, running: true).map(&:cmd)
  end

  def test_a_command_in_both_files_is_listed_once
    done = rec(2, 25, cmd: "server")
    done.started_at = 20
    open_tab("120000", rec(1, 10), done, running: unfinished(2, 20))
    found = all_tabs.last(5, running: true)
    assert_equal([["c10", 0], ["server", 0]], found.map { |r| [r.cmd, r.exit] })
  end

  # The command ends after its running file was read and before the log is.
  def test_a_command_that_finishes_while_reading_is_listed_once
    path = open_tab("120000", running: unfinished(2, 20))
    done = rec(2, 25, cmd: "server")
    done.started_at = 20
    log_class = Oops::SessionLog
    log_class.alias_method(:__orig_last, :last)
    log_class.define_method(:last) do |*args, **opts|
      log_class.new(path).append(done)
      __orig_last(*args, **opts)
    end
    assert_equal([["server", 0]], all_tabs.last(5, running: true).map { |r| [r.cmd, r.exit] })
  ensure
    log_class.alias_method(:last, :__orig_last)
    log_class.remove_method(:__orig_last)
  end
end
