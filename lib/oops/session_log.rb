require "time"

module Oops
  # Append-only JSONL log of captured commands for one shell session. A log
  # that grows past its cap is rewritten to keep only its newest records.
  class SessionLog
    CHUNK_SIZE = 64 * 1024
    DEFAULT_MAX_BYTES = 50 * 1024 * 1024
    # When a log passes its cap it is cut to this share of the cap, so a busy
    # tab is not rewritten on every command.
    TRIM_TO = 0.75
    LOG_NAME = /\A(\d{8}-\d{6})-(\d+)\.jsonl\z/
    # `ps` rounds a start time down to the second and file systems may round
    # mtimes; the slack keeps such rounding from closing a live tab.
    START_SLACK = 5
    # How often an open tab checks its log for records older than max_age.
    AGE_CHECK_INTERVAL = 3600

    attr_reader :path

    def self.new_path(dir, pid: Process.pid, now: Time.now)
      stamp = now.strftime("%Y%m%d-%H%M%S")
      File.join(dir, "#{stamp}-#{pid}.jsonl")
    end

    def self.process_alive?(pid)
      Process.kill(0, pid)
      true
    rescue Errno::EPERM
      true
    rescue SystemCallError, RangeError
      false
    end

    # Whether the tab whose log was last written at written_at is still open.
    # Process ids are reused, and the recorder starts before it ever writes its
    # log, so a live process that started after the last write is someone
    # else and the log is closed. The mtime is used rather than the time in
    # the log name, which is local time without a zone. When the start time
    # cannot be read, the log is kept.
    def self.session_alive?(pid, written_at, alive: method(:process_alive?),
                            started_at: method(:process_started_at))
      return false unless alive.call(pid)

      started = started_at.call(pid)
      started.nil? || started <= written_at + START_SLACK
    end

    # `ps -o lstart` prints the same fixed format on macOS and Linux in the C
    # locale, e.g. "Wed Nov  4 22:33:04 2026". Nil when it cannot be read.
    def self.process_started_at(pid)
      out = IO.popen({ "LC_ALL" => "C" }, ["ps", "-o", "lstart=", "-p", pid.to_s],
                     err: File::NULL, &:read)
      Time.strptime(out.split.join(" "), "%a %b %d %H:%M:%S %Y")
    rescue SystemCallError, ArgumentError
      nil
    end

    # Deletes logs of finished sessions: with max_age, those last written more
    # than max_age seconds ago; then the oldest, until the total size of all
    # session logs is at most max_bytes. Logs of live sessions are kept.
    def self.rotate!(dir, max_bytes: DEFAULT_MAX_BYTES, max_age: nil, now: Time.now,
                     alive: method(:session_alive?))
      logs = list(dir)
      if max_age
        logs = logs.reject do |log|
          next false if log[:mtime] >= now - max_age || alive.call(log[:pid], log[:mtime])

          remove_log(File.join(dir, log[:name]))
          true
        end
      end
      total = logs.sum { |l| l[:size] }
      logs.sort_by { |l| l[:name] }.each do |log|
        break if total <= max_bytes
        next if alive.call(log[:pid], log[:mtime])

        remove_log(File.join(dir, log[:name]))
        total -= log[:size]
      end
    rescue Errno::ENOENT
      nil
    end

    # Logs of finished sessions, without deleting them. A missing directory
    # yields an empty array.
    def self.closed_logs(dir, alive: method(:session_alive?))
      list(dir).reject { |log| alive.call(log[:pid], log[:mtime]) }
    rescue Errno::ENOENT
      []
    end

    # Deletes the logs of all finished sessions. Returns how many it deleted.
    def self.clear!(dir, alive: method(:session_alive?))
      dead = closed_logs(dir, alive: alive)
      dead.each { |log| remove_log(File.join(dir, log[:name])) }
      dead.size
    end

    def self.list(dir)
      Dir.children(dir).filter_map do |name|
        m = LOG_NAME.match(name)
        next unless m

        stat = begin
          File.stat(File.join(dir, name))
        rescue SystemCallError
          next
        end
        { name: name, pid: m[2].to_i, size: stat.size, mtime: stat.mtime }
      end
    end

    def self.remove_log(file)
      [file, "#{file}.paused", "#{file}.status", "#{file}.trim", "#{file}.running", "#{file}.running.tmp"].each do |f|
        File.delete(f)
      rescue Errno::ENOENT
        nil
      end
    end
    private_class_method :remove_log

    # With max_age (seconds), records that ended longer ago than that are
    # dropped from the log as new ones are appended.
    def initialize(path, max_bytes: DEFAULT_MAX_BYTES, max_age: nil)
      @path = path
      @max_bytes = max_bytes
      @max_age = max_age
      @next_age_check = nil
    end

    # Raises if the record cannot be written. Trimming the log, by size or by
    # age, is best effort and never raises.
    def append(record, now: Time.now)
      line = record.to_json_line
      size = File.open(@path, File::APPEND | File::CREAT | File::WRONLY, 0o600) do |f|
        f.syswrite(line)
        f.size
      end
      if size > @max_bytes
        trim
      elsif age_check_due?(now)
        expire((now - @max_age).to_i)
      end
    end

    # Yields records newest first. Unparsable lines are skipped. The block can
    # return :stop to end the iteration.
    def each_backward
      return enum_for(:each_backward) unless block_given?

      File.open(@path, "rb") do |io|
        each_line_backward(io) do |line|
          record = parse(line)
          next unless record
          return nil if yield(record) == :stop
        end
      end
      nil
    rescue Errno::ENOENT
      nil
    end

    # Newest count finished, non-oops records, oldest first. With failed_only,
    # only records with a non-zero integer exit status count toward the limit;
    # with containing, only records whose command or output contain that text.
    def last(count, skip_oops: true, failed_only: false, containing: nil)
      found = []
      each_backward do |r|
        next if r.exit.nil? || (skip_oops && r.oops_self?)
        next if failed_only && (!r.exit.is_a?(Integer) || r.exit.zero?)
        next if containing && !r.contains?(containing)

        found << r
        :stop if found.size >= count
      end
      found.reverse
    end

    def last_failed
      last(1, failed_only: true).first
    end

    # Replaces the file next to the log that holds the unfinished command of
    # this tab, as one line in the format of the log. It is renamed into place
    # so a reader never sees half of it. Raises if it cannot be written.
    def write_running(record)
      tmp = "#{running_path}.tmp"
      remove_file(tmp)
      File.open(tmp, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |f| f.write(record.to_json_line) }
      File.rename(tmp, running_path)
    rescue StandardError
      remove_file(tmp)
      raise
    end

    def remove_running
      remove_file(running_path)
      remove_file("#{running_path}.tmp")
    end

    # The unfinished command and the time of its last saved output, or nil. A
    # recorder that was killed leaves its file behind, and a command that just
    # finished is in the log before its file is deleted; both give nil.
    def running
      pid = LOG_NAME.match(File.basename(@path))&.[](2)
      return unless pid

      line, written_at = File.open(running_path, "rb") { |f| [f.read, f.mtime] }
      record = parse(line)
      return if record.nil? || logged?(record) || !SessionLog.session_alive?(pid.to_i, written_at)

      [record, written_at]
    rescue SystemCallError
      nil
    end

    def paused?
      File.exist?(pause_path)
    end

    def pause!
      File.open(pause_path, File::CREAT | File::WRONLY, 0o600, &:itself)
    end

    def resume!
      File.delete(pause_path)
    rescue Errno::ENOENT
      nil
    end

    # The recorder opens the log for each record it appends, so the file can
    # be cut to nothing while the session goes on.
    def empty!
      File.truncate(@path, 0)
      remove_running
    end

    private

    def pause_path
      "#{@path}.paused"
    end

    def running_path
      "#{@path}.running"
    end

    # Records are in the order they ended, so the search stops at the first
    # one that ended before this command started.
    def logged?(record)
      each_backward do |r|
        return true if r.same_command?(record)
        break if r.ended_at.to_i < record.started_at.to_i
      end
      false
    end

    # Rewrites the log with the newest complete records that fit in TRIM_TO
    # of the cap (always at least the newest one).
    def trim
      rewrite(newest_lines((@max_bytes * TRIM_TO).to_i))
    end

    def age_check_due?(now)
      return false unless @max_age
      return false if @next_age_check && now < @next_age_check

      @next_age_check = now + AGE_CHECK_INTERVAL
      true
    end

    # Records are appended in the order they end, so the first line is the
    # oldest; the log is rewritten only when that one is too old or unreadable.
    def expire(cutoff)
      first = File.open(@path, "rb", &:gets)
      return if first.nil?

      record = parse(first.chomp)
      return if record && record.ended_at.to_i >= cutoff

      rewrite(lines_ended_since(cutoff))
    rescue StandardError
      nil
    end

    # Newest lines first, back to the first record that ended before cutoff.
    def lines_ended_since(cutoff)
      lines = []
      File.open(@path, "rb") do |io|
        each_line_backward(io) do |line|
          record = parse(line)
          next unless record
          break if record.ended_at.to_i < cutoff

          lines << line
        end
      end
      lines
    end

    # Replaces the log with keep (newest first). The new file is written next
    # to the log and renamed over it, so a reader sees either the old or the
    # new log, never a mix.
    def rewrite(keep)
      tmp = "#{@path}.trim"
      remove_file(tmp)
      File.open(tmp, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |f|
        keep.reverse_each { |l| f.write(l, "\n") }
      end
      File.rename(tmp, @path)
    rescue StandardError
      remove_file(tmp) if tmp
      nil
    end

    # Newest lines first, as many as fit in limit bytes (newlines included),
    # but at least one.
    def newest_lines(limit)
      lines = []
      total = 0
      File.open(@path, "rb") do |io|
        each_line_backward(io) do |line|
          next if line.empty?
          break if !lines.empty? && total + line.bytesize + 1 > limit

          lines << line
          total += line.bytesize + 1
        end
      end
      lines
    end

    def remove_file(file)
      File.delete(file)
    rescue SystemCallError
      nil
    end

    def parse(line)
      return nil if line.empty?

      Record.from_json_line(line)
    rescue Record::ParseError
      nil
    end

    def read_chunk(io, offset, length)
      io.seek(offset)
      io.read(length)
    end

    # Yields complete lines (without newline) from the end of the file. An
    # unterminated tail, if any, is ignored as a partial write.
    def each_line_backward(io, &)
      pos = io.size
      return if pos.zero?

      discard = read_chunk(io, pos - 1, 1) != "\n"
      carry = "".b
      while pos.positive?
        len = [CHUNK_SIZE, pos].min
        pos -= len
        parts = (read_chunk(io, pos, len) + carry).split("\n", -1)
        if discard
          if parts.size > 1
            parts.pop
            discard = false
          else
            parts.clear
          end
        end
        carry = pos.positive? && !parts.empty? ? parts.shift : "".b
        parts.reverse_each(&)
      end
    end
  end
end
