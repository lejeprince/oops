require "test_helper"

class ConfigTest < Minitest::Test
  def test_defaults_without_file
    c = Oops::Config.load("/nonexistent/config.yml")
    assert_equal({}, c.replace)
    assert_equal [], c.secrets
    assert_equal "auto", c.clipboard
    assert_equal 7, c.retention_days
    assert_equal 30, c.github_collapse_lines
    assert_equal [], c.warnings
  end

  # Reading the YAML library costs about 5 ms, which most runs (no config
  # file) do not need to pay.
  def test_yaml_is_not_loaded_without_a_config_file
    code = 'require "oops"; Oops::Config.load("/nonexistent/config.yml"); ' \
           "exit($LOADED_FEATURES.grep(/psych|yaml/).empty? ? 0 : 1)"
    lib = File.expand_path("../lib", __dir__)
    # RubyGems and Bundler can load yaml themselves (for .gemrc, for one), so
    # run without them.
    env = { "RUBYOPT" => nil, "RUBYLIB" => nil }
    assert system(env, RbConfig.ruby, "--disable-gems", "-I", lib, "-e", code),
           "yaml was loaded without a config file"
  end

  def test_loads_and_sorts_replace_longest_first
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "replace:\n  ab: x\n  abcd: y\nsecrets:\n  - 'sk_\\w+'\nclipboard: pbcopy\nbogus: 1\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal %w[abcd ab], c.replace.keys
      assert_equal [/sk_\w+/], c.secrets
      assert_equal "pbcopy", c.clipboard
      assert_equal ["unknown key: bogus"], c.warnings
    end
  end

  def test_unknown_key_close_to_a_known_one_suggests_it
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "clipbord: pbcopy\nretention_day: 3\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal ["unknown key: clipbord (did you mean clipboard?)",
                    "unknown key: retention_day (did you mean retention_days?)"], c.warnings
      assert_equal "auto", c.clipboard
    end
  end

  def test_blank_replace_key_warns_and_is_skipped
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "replace:\n  \"\": laptop\n  ab: x\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal({ "ab" => "x" }, c.replace)
      assert_equal ["blank replace key ignored"], c.warnings

      File.write("#{d}/c.yml", "replace:\n  ~: laptop\n  ab: x\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal({ "ab" => "x" }, c.replace)
      assert_equal ["blank replace key ignored"], c.warnings
    end
  end

  # A key made of spaces is real text to replace, so it is kept.
  def test_space_replace_key_is_kept
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "replace:\n  \" \": _\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal({ " " => "_" }, c.replace)
      assert_empty c.warnings
    end
  end

  def test_broken_yaml_warns_and_uses_defaults
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "replace: [unclosed")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal({}, c.replace)
      assert_match(/could not parse/, c.warnings.first)
    end
  end

  def test_invalid_regex_warns_and_is_skipped
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "secrets:\n  - '(unclosed'\n  - 'ok\\d'\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal [/ok\d/], c.secrets
      assert_equal 1, c.warnings.size
      assert_match(/invalid secret pattern/, c.warnings.first)
    end
  end

  def test_blank_secret_is_skipped_with_warning
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "secrets:\n  - ''\n  - \n  - 'ok'\nclipboard: ''\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal [/ok/], c.secrets
      assert_equal 2, c.warnings.size
      assert_equal "auto", c.clipboard
    end
  end

  def test_secret_matching_empty_text_is_skipped_with_warning
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "secrets:\n  - 'x*'\n  - '(a|)'\n  - 'ok\\d+'\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal [/ok\d+/], c.secrets
      assert_equal ['secret pattern "x*" matches empty text; ignored',
                    'secret pattern "(a|)" matches empty text; ignored'], c.warnings
    end
  end

  def test_wrong_types_warn_and_are_ignored
    Dir.mktmpdir do |d|
      File.write("#{d}/c.yml", "replace: [a, b]\nsecrets: nope\n")
      c = Oops::Config.load("#{d}/c.yml")
      assert_equal({}, c.replace)
      assert_equal [], c.secrets
      assert_equal 2, c.warnings.size
    end
  end

  def test_replace_is_mutable
    c = Oops::Config.load("/nonexistent/config.yml")
    c.replace["a"] = "b"
    assert_equal({ "a" => "b" }, c.replace)
  end

  def test_boolean_clipboard_means_auto
    Dir.mktmpdir do |d|
      path = File.join(d, "c.yml")
      { "true" => "auto", "false" => "auto", "\"true\"" => "auto", "xsel" => "xsel" }.each do |yaml, want|
        File.write(path, "clipboard: #{yaml}\n")
        assert_equal want, Oops::Config.new(path).clipboard, yaml
      end
    end
  end

  def test_nil_path_uses_xdg_config_home
    Dir.mktmpdir do |d|
      FileUtils.mkdir_p("#{d}/oops")
      File.write("#{d}/oops/config.yml", "clipboard: xclip\n")
      assert_equal "xclip", Oops::Config.load(nil, env: { "XDG_CONFIG_HOME" => d }).clipboard
    end
  end
end

class PathsTest < Minitest::Test
  def test_xdg_and_fallbacks
    assert_equal "/c/oops/config.yml", Oops::Paths.config_file(env: { "XDG_CONFIG_HOME" => "/c" })
    assert_equal "/s/oops/sessions", Oops::Paths.sessions_dir(env: { "XDG_STATE_HOME" => "/s" })
    assert_equal File.join(Dir.home, ".config/oops/config.yml"), Oops::Paths.config_file(env: {})
    assert_equal File.join(Dir.home, ".local/state/oops/sessions"), Oops::Paths.sessions_dir(env: {})
    empty = { "XDG_CONFIG_HOME" => "" }
    assert_equal File.join(Dir.home, ".config/oops/config.yml"), Oops::Paths.config_file(env: empty)
  end

  def test_ensure_sessions_dir_creates_private_dir
    Dir.mktmpdir do |d|
      dir = Oops::Paths.ensure_sessions_dir!(env: { "XDG_STATE_HOME" => d })
      assert_equal "#{d}/oops/sessions", dir
      assert_equal 0o700, File.stat(dir).mode & 0o777
    end
  end

  def test_ensure_sessions_dir_tightens_existing_perms
    Dir.mktmpdir do |d|
      FileUtils.mkdir_p("#{d}/oops/sessions", mode: 0o755)
      File.chmod(0o755, "#{d}/oops/sessions")
      dir = Oops::Paths.ensure_sessions_dir!(env: { "XDG_STATE_HOME" => d })
      assert_equal 0o700, File.stat(dir).mode & 0o777
    end
  end

  def test_retention_days
    Dir.mktmpdir do |d|
      path = File.join(d, "c.yml")
      { "30" => 30, "1" => 1, "false" => nil }.each do |yaml, want|
        File.write(path, "retention_days: #{yaml}\n")
        c = Oops::Config.new(path)
        want.nil? ? assert_nil(c.retention_days, yaml) : assert_equal(want, c.retention_days, yaml)
        assert_equal [], c.warnings, yaml
      end
    end
  end

  def test_invalid_retention_days_warns_and_keeps_the_default
    Dir.mktmpdir do |d|
      path = File.join(d, "c.yml")
      %w[0 -3 1.5 week true].each do |yaml|
        File.write(path, "retention_days: #{yaml}\n")
        c = Oops::Config.new(path)
        assert_equal 7, c.retention_days, yaml
        assert_equal ["retention_days must be a whole number of days (at least 1) or false; using 7"],
                     c.warnings, yaml
      end
    end
  end

  def test_github_collapse_lines
    Dir.mktmpdir do |d|
      path = File.join(d, "c.yml")
      { "30" => 30, "0" => 0, "5" => 5, "false" => nil }.each do |yaml, want|
        File.write(path, "github_collapse_lines: #{yaml}\n")
        c = Oops::Config.new(path)
        want.nil? ? assert_nil(c.github_collapse_lines, yaml) : assert_equal(want, c.github_collapse_lines, yaml)
        assert_equal [], c.warnings, yaml
      end
    end
  end

  def test_invalid_github_collapse_lines_warns_and_keeps_the_default
    Dir.mktmpdir do |d|
      path = File.join(d, "c.yml")
      %w[-1 1.5 always true].each do |yaml|
        File.write(path, "github_collapse_lines: #{yaml}\n")
        c = Oops::Config.new(path)
        assert_equal 30, c.github_collapse_lines, yaml
        assert_equal ["github_collapse_lines must be a whole number (at least 0) or false; using 30"],
                     c.warnings, yaml
      end
    end
  end
end
