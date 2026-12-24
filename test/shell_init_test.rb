require "test_helper"

class ShellInitTest < Minitest::Test
  def test_zsh_snippet_mentions_guards_and_marker_prefix
    s = Oops::ShellInit.snippet("zsh")
    %w[OOPS_TTY OOPS_DISABLE ZSH_ARGZERO add-zsh-hook preexec precmd].each { |w| assert_includes s, w }
    assert_includes s, "\\033_oops;start;"
  end

  def test_bash_snippet_is_bash32_safe
    s = Oops::ShellInit.snippet("bash")
    ["PROMPT_COMMAND", "DEBUG", "login_shell", "history 1"].each { |w| assert_includes s, w }
    refute_match(/\$\{[^}]*,,|\[\[ .* =~ .*\(\?|declare -A|mapfile|\$EPOCHSECONDS/, s)
  end

  def test_fish_snippet_mentions_guards_events_and_marker_prefix
    s = Oops::ShellInit.snippet("fish")
    %w[OOPS_TTY OOPS_DISABLE fish_preexec fish_postexec is-login].each { |w| assert_includes s, w }
    assert_includes s, "\\e_oops;start;"
  end

  def test_unknown_shell_raises = assert_raises(ArgumentError) { Oops::ShellInit.snippet("tcsh") }

  # Each snippet exports the name of the shell that loaded it, so doctor and
  # the not-recording hint can prefer it over the login shell in $SHELL.
  def test_snippets_export_the_loaded_shell_name
    assert_includes Oops::ShellInit.snippet("zsh"), "export __OOPS_SHELL=zsh"
    assert_includes Oops::ShellInit.snippet("bash"), "export __OOPS_SHELL=bash"
    assert_includes Oops::ShellInit.snippet("fish"), "set -gx __OOPS_SHELL fish"
  end

  def test_snippets_parse
    Dir.mktmpdir do |d|
      File.write("#{d}/z", Oops::ShellInit.snippet("zsh"))
      assert system("zsh", "-n", "#{d}/z") if system("which zsh >/dev/null")
      File.write("#{d}/b", Oops::ShellInit.snippet("bash"))
      assert system("bash", "-n", "#{d}/b")
      File.write("#{d}/f", Oops::ShellInit.snippet("fish"))
      assert system("fish", "-n", "#{d}/f") if system("which fish >/dev/null")
    end
  end

  def test_zsh_snippet_parses_with_ignore_close_braces
    skip "zsh not installed" unless system("which zsh >/dev/null")
    Dir.mktmpdir do |d|
      File.write("#{d}/z", Oops::ShellInit.snippet("zsh"))
      assert system("zsh", "-n", "-o", "IGNORE_CLOSE_BRACES", "#{d}/z")
    end
  end

  def test_bin_is_embedded_as_one_quoted_word
    bin = "/opt/it's a dir/oops"
    %w[zsh bash].each do |shell|
      s = Oops::ShellInit.snippet(shell, bin: bin)
      refute_includes s, "__OOPS_BIN__"
      line = s[/^\s*__oops_bin=.*$/]
      out = IO.popen([shell, "-c", "#{line}; printf %s \"$__oops_bin\""], &:read)
      assert_equal bin, out, shell
    end
  end

  # fish single quotes have no '\'' form; a quote is written \' there.
  def test_bin_is_embedded_as_one_quoted_word_for_fish
    skip "fish not installed" unless system("which fish >/dev/null")
    bin = "/opt/it's a \\dir/oops"
    s = Oops::ShellInit.snippet("fish", bin: bin)
    refute_includes s, "__OOPS_BIN__"
    line = s[/^\s*set -g __oops_bin .*$/]
    out = IO.popen(["fish", "-c", "#{line}; printf %s $__oops_bin"], &:read)
    assert_equal bin, out
  end

  def test_snippets_do_nothing_when_not_interactive
    %w[zsh bash fish].each do |shell|
      next if shell != "bash" && !system("which #{shell} >/dev/null")

      out = IO.popen([shell, "-c", "#{Oops::ShellInit.snippet(shell, bin: '/nonexistent/oops')}\necho alive"],
                     err: %i[child out], &:read)
      assert_equal "alive\n", out, shell
    end
  end
end
