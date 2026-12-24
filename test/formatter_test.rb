require "test_helper"

class FormatterTest < Minitest::Test
  def rec(cmd:, out:, exit: 0)
    Oops::Record.new(seq: 1, cmd: cmd, cwd: "/", started_at: 0, ended_at: 0, exit: exit,
                     output: out.b, dropped_bytes: 0, fullscreen: false)
  end

  def fmt(**) = Oops::Formatter.new(config: Oops::Config.load("/none"), home: "/Users/takeuchi", **)

  def test_default_shape_with_exit
    r = fmt.format([rec(cmd: "bundle exec rspec", out: "....F\n\n", exit: 1)])
    assert_equal "```\n$ bundle exec rspec\n....F\n(exit 1)\n```\n", r.text
  end

  def test_exit_zero_omitted
    assert_equal "```\n$ ls\na\n```\n", fmt.format([rec(cmd: "ls", out: "a\n")]).text
  end

  def test_multiline_command_indented
    assert_includes fmt.format([rec(cmd: "cat <<EOF\nhi\nEOF", out: "hi\n")]).text, "$ cat <<EOF\n  hi\n  EOF\n"
  end

  def test_fence_grows_when_output_has_backticks
    t = fmt.format([rec(cmd: "cat x", out: "```\n")]).text
    assert t.start_with?("````\n")
    assert t.end_with?("````\n")
  end

  def test_home_replaced_and_secret_masked_in_command_and_output
    r = fmt.format([rec(cmd: "export TOKEN=abc123 && cd /Users/takeuchi/dev",
                        out: "/Users/takeuchi/dev ghp_#{'a' * 36}\n")])
    assert_includes r.text, "$ export TOKEN=[secret] && cd ~/dev\n~/dev [secret]\n"
    assert_equal 2, r.masked_count
    assert_equal "export TOKEN=[secret] && cd ~/dev", r.command_line
  end

  def test_show_secrets_disables_masking_and_replace
    cfg = Oops::Config.load("/none")
    cfg.replace["takeuchi"] = "dev"
    r = Oops::Formatter.new(config: cfg, home: "/Users/takeuchi", show_secrets: true)
                       .format([rec(cmd: "echo takeuchi", out: "ghp_#{'a' * 36}\n")])
    assert_includes r.text, "echo takeuchi"
    assert_equal 0, r.masked_count
  end

  def test_replace_table_longest_first
    cfg = Oops::Config.load("/none")
    cfg.replace.merge!("MacBook-Pro" => "laptop", "takeuchi" => "dev")
    assert_includes Oops::Formatter.new(config: cfg).format([rec(cmd: "x", out: "takeuchi@MacBook-Pro\n")]).text,
                    "dev@laptop"
  end

  def iso(seconds) = Time.at(seconds).strftime("%Y-%m-%dT%H:%M:%S%:z")

  def test_directory_shortens_home_and_masks_secrets
    r = rec(cmd: "ls", out: "")
    r.cwd = "/Users/takeuchi/ghp_#{'a' * 36}"
    assert_equal "~/[secret]", fmt.directory(r)
    r.cwd = nil
    assert_nil fmt.directory(r)
  end

  def test_directory_on_one_line_escapes_control_characters_and_survives_bad_bytes
    r = rec(cmd: "ls", out: "")
    r.cwd = "/tmp/a\nb\e[31mc"
    assert_equal "/tmp/a\nbc", fmt.directory(r)
    assert_equal '/tmp/a\nbc', fmt.directory(r, one_line: true)
    r.cwd = "/tmp/\xFF\n".dup.force_encoding(Encoding::UTF_8)
    assert_equal "/tmp/�\\n", fmt.directory(r, one_line: true)
  end

  def test_json_lists_cleaned_records_oldest_first
    a = rec(cmd: "export TOKEN=abc123 ", out: "\e[31m/Users/takeuchi/app\e[0m ghp_#{'a' * 36}\n\n", exit: 1)
    a.cwd = "/Users/takeuchi/app"
    a.started_at = 1_761_912_185
    a.ended_at = 1_761_912_190
    b = rec(cmd: "true", out: "")
    b.started_at = nil
    b.ended_at = nil
    text = fmt.json([a, b])
    assert text.end_with?("]\n")
    assert_equal [{ "command" => "export TOKEN=[secret]", "cwd" => "~/app", "exit" => 1, "running" => false,
                    "started_at" => iso(1_761_912_185), "ended_at" => iso(1_761_912_190),
                    "output" => "~/app [secret]", "secrets_masked" => 2 },
                  { "command" => "true", "cwd" => "/", "exit" => 0, "running" => false,
                    "started_at" => nil, "ended_at" => nil,
                    "output" => "", "secrets_masked" => 0 }],
                 JSON.parse(text)
  end

  def test_a_running_command_is_marked_in_every_format
    r = rec(cmd: "npm run dev", out: "ready\n", exit: nil)
    r.started_at = 1_761_912_185
    r.ended_at = nil
    assert_equal "```\n$ npm run dev\nready\n(running)\n```\n", fmt.format([r]).text
    assert_equal({ "exit" => nil, "running" => true, "started_at" => iso(1_761_912_185), "ended_at" => nil },
                 JSON.parse(fmt.json([r])).first.slice("exit", "running", "started_at", "ended_at"))
    r.output = "x\n" * 120
    assert_includes fmt(github: true).format([r]).text,
                    "<summary><code>$ npm run dev</code> — running, 120 lines</summary>"
  end

  def test_json_masks_directory_secrets_without_counting_them
    r = rec(cmd: "true", out: "")
    r.cwd = "/tmp/ghp_#{'a' * 36}"
    item = JSON.parse(fmt.json([r])).first
    assert_equal "/tmp/[secret]", item["cwd"]
    assert_equal 0, item["secrets_masked"]
  end

  def test_json_keeps_output_lines_and_multiline_commands
    r = rec(cmd: "cat <<EOF\nhi\nEOF", out: "one\r\n  two\n")
    item = JSON.parse(fmt.json([r])).first
    assert_equal "cat <<EOF\nhi\nEOF", item["command"]
    assert_equal "one\n  two", item["output"]
  end

  def test_json_with_show_secrets_keeps_the_raw_text
    r = rec(cmd: "cd /Users/takeuchi", out: "ghp_#{'a' * 36}\n")
    r.cwd = "/Users/takeuchi"
    item = JSON.parse(fmt(show_secrets: true).json([r])).first
    assert_equal 0, item["secrets_masked"]
    assert_equal ["cd /Users/takeuchi", "/Users/takeuchi", "ghp_#{'a' * 36}"],
                 item.values_at("command", "cwd", "output")
  end

  def test_multiple_records_in_one_fence
    t = fmt.format([rec(cmd: "a", out: "1\n"), rec(cmd: "b", out: "2\n", exit: 2)]).text
    assert_equal "```\n$ a\n1\n\n$ b\n2\n(exit 2)\n```\n", t
  end

  def test_github_short
    t = fmt(github: true).format([rec(cmd: "ls", out: "a\n", exit: 1)]).text
    assert_equal "```console\n$ ls\na\n(exit 1)\n```\n", t
  end

  def test_time_adds_a_comment_line_before_each_command
    at = 1_761_912_185
    stamp = Time.at(at).strftime("%Y-%m-%d %H:%M:%S %:z")
    epoch = Time.at(0).strftime("%Y-%m-%d %H:%M:%S %:z")
    r = rec(cmd: "ls", out: "a\n")
    r.started_at = at
    t = fmt(time: true).format([r, rec(cmd: "b", out: "2\n", exit: 2)]).text
    assert_equal "```\n# #{stamp}\n$ ls\na\n\n# #{epoch}\n$ b\n2\n(exit 2)\n```\n", t
  end

  def test_time_is_skipped_when_the_record_has_no_start_time
    r = rec(cmd: "ls", out: "a\n")
    r.started_at = nil
    assert_equal "```\n$ ls\na\n```\n", fmt(time: true).format([r]).text
  end

  def test_time_appears_in_github_summary
    out = "#{(1..31).map { 'l' }.join("\n")}\n"
    r = rec(cmd: "ls", out: out, exit: 1)
    r.started_at = 1_761_912_185
    stamp = Time.at(1_761_912_185).strftime("%Y-%m-%d %H:%M:%S %:z")
    t = fmt(github: true, time: true).format([r]).text
    assert t.start_with?("<details>\n<summary><code>$ ls</code> — exit 1, 31 lines, #{stamp}</summary>\n\n")
    assert_includes t, "```console\n# #{stamp}\n$ ls\n"
  end

  def test_output_only_drops_the_command_line_but_keeps_exit
    r = fmt(output_only: true).format([rec(cmd: "bundle exec rspec", out: "....F\n", exit: 1)])
    assert_equal "```\n....F\n(exit 1)\n```\n", r.text
    assert_equal "bundle exec rspec", r.command_line
  end

  def test_output_only_with_empty_output_is_an_empty_fence
    assert_equal "```\n```\n", fmt(output_only: true).format([rec(cmd: "cd foo", out: "")]).text
  end

  def test_output_only_keeps_the_time_line
    r = rec(cmd: "ls", out: "a\n")
    r.started_at = 1_761_912_185
    stamp = Time.at(1_761_912_185).strftime("%Y-%m-%d %H:%M:%S %:z")
    assert_equal "```\n# #{stamp}\na\n```\n", fmt(output_only: true, time: true).format([r]).text
  end

  def test_output_only_github_summary_has_no_command
    out = "#{(1..31).map { 'l' }.join("\n")}\n"
    t = fmt(github: true, output_only: true).format([rec(cmd: "ls", out: out, exit: 1)]).text
    assert t.start_with?("<details>\n<summary>exit 1, 31 lines</summary>\n\n```console\nl\n")
    refute_includes t, "$ ls"
  end

  def test_github_long_is_collapsed
    out = "#{(1..31).map { 'l' }.join("\n")}\n"
    t = fmt(github: true).format([rec(cmd: "ls", out: out, exit: 1)]).text
    assert t.start_with?("<details>\n<summary><code>$ ls</code> — exit 1, 31 lines</summary>\n\n```console\n")
    assert t.end_with?("```\n\n</details>\n")
  end

  def test_github_collapse_lines_configures_the_limit
    out = "#{(1..6).map { 'l' }.join("\n")}\n"
    r = rec(cmd: "ls", out: out, exit: 1)
    refute_includes fmt(github: true, github_collapse_lines: 6).format([r]).text, "<details>"
    assert_includes fmt(github: true, github_collapse_lines: 5).format([r]).text, "<details>"
  end

  def test_github_collapse_lines_zero_always_folds_and_false_never
    long = "#{(1..31).map { 'l' }.join("\n")}\n"
    refute_includes fmt(github: true, github_collapse_lines: false).format([rec(cmd: "ls", out: long)]).text,
                    "<details>"
    assert_includes fmt(github: true, github_collapse_lines: 0).format([rec(cmd: "ls", out: "a\n")]).text,
                    "<details>"
  end

  def test_invalid_utf8_scrubbed
    assert_includes fmt.format([rec(cmd: "x", out: "a\xffb\n")]).text, "a�b"
  end

  def test_lines_counted_after_formatting
    assert_equal 2, fmt.format([rec(cmd: "x", out: "a\nb\n\n\n")]).lines
  end

  def test_github_multiple_records_get_own_blocks
    long = "#{(1..31).map { 'l' }.join("\n")}\n"
    t = fmt(github: true).format([rec(cmd: "a", out: "1\n"), rec(cmd: "b", out: long)]).text
    assert t.start_with?("```console\n$ a\n1\n```\n\n<details>\n<summary><code>$ b</code> — 31 lines</summary>")
    assert t.end_with?("```\n\n</details>\n")
  end

  def test_github_summary_is_escaped_and_single_line
    long = "#{(1..31).map { 'l' }.join("\n")}\n"
    t = fmt(github: true).format([rec(cmd: "echo '<a&b>'\nls", out: long)]).text
    assert_includes t, "<summary><code>$ echo '&lt;a&amp;b&gt;' ls</code> — 31 lines</summary>"
    assert_includes t, "$ echo '<a&b>'\n  ls\n"
  end

  def test_empty_output_shows_only_command
    r = fmt.format([rec(cmd: "cd foo", out: "")])
    assert_equal "```\n$ cd foo\n```\n", r.text
    assert_equal 0, r.lines
  end

  def test_fullscreen_record_is_plain
    r = Oops::Record.new(seq: 1, cmd: "vim x", cwd: "/", started_at: 0, ended_at: 0, exit: 0,
                         output: "[fullscreen app output not captured]\n".b, dropped_bytes: 0, fullscreen: true)
    assert_equal "```\n$ vim x\n[fullscreen app output not captured]\n```\n", fmt.format([r]).text
  end

  def test_home_prefix_only_at_path_boundary
    t = fmt.format([rec(cmd: "ls /Users/takeuchi2 /Users/takeuchi", out: "/Users/takeuchi2/x\n")]).text
    assert_includes t, "$ ls /Users/takeuchi2 ~\n/Users/takeuchi2/x\n"
  end

  def test_ansi_stripped_from_output
    assert_includes fmt.format([rec(cmd: "x", out: "\e[31mred\e[0m\n")]).text, "\nred\n"
  end

  def test_large_single_line_is_fast
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    fmt.format([rec(cmd: "x", out: "#{'a' * 1_000_000}\n")])
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2.0
  end

  def test_zsh_prompt_sp_filler_is_removed
    filler = "\e[1m\e[7m%\e[27m\e[1m\e[0m#{' ' * 79}\r \r"
    r = fmt.format([rec(cmd: "printf foo", out: "foo#{filler}")])
    assert_equal ["```\n$ printf foo\nfoo\n```\n", 1], [r.text, r.lines]
    r = fmt.format([rec(cmd: "echo bar", out: "bar\r\n#{filler}")])
    assert_equal ["```\n$ echo bar\nbar\n```\n", 1], [r.text, r.lines]
  end
end
