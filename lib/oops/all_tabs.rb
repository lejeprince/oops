module Oops
  # The logs of every tab in the sessions directory (this one, other open tabs
  # and closed tabs whose logs are still kept), read as one history ordered by
  # the time each command ended. Used by --all-tabs. Commands that are still
  # running can be asked for; they are ordered by the time of their last output.
  #
  # Each log is asked for its own newest count matches and the results are
  # sorted, rather than streaming all logs at once: that keeps one file open at
  # a time however many logs there are, and still reads only count records per
  # log unless the filter is rare.
  class AllTabs
    # own_log is the log of the tab oops runs in, if any. Its running command
    # is never returned: that is oops itself, or an agent whose screen shows
    # the text being searched for. Compared by name, as the directory may be
    # spelled in another way.
    def initialize(dir, own_log: nil)
      @dir = dir
      @own_name = File.basename(own_log.to_s)
    end

    # Same contract as SessionLog#last: the newest count finished, non-oops
    # records (only failed ones with failed_only, only those containing the
    # text with containing), oldest first. Commands that ended at the same
    # time are ordered by log name, then by their place in the log. With
    # running, unfinished commands count too.
    def last(count, failed_only: false, containing: nil, running: false)
      found = logs.flat_map do |name|
        log = SessionLog.new(File.join(@dir, name))
        # Read before the log, so a command that finishes in between is found
        # in at least one of them.
        open_command, output_at = log.running if running && name != @own_name
        done = log.last(count, failed_only: failed_only, containing: containing)
        entries = done.map { |record| [record.ended_at.to_i, name, record] }
        if open_command && shown?(open_command, containing) && done.none? { |r| r.same_command?(open_command) }
          entries << [output_at.to_i, name, open_command]
        end
        entries
      rescue SystemCallError
        []
      end
      found.sort_by { |time, name, record| [time, name, record.seq.to_i] }
           .last(count).map(&:last)
    end

    private

    def shown?(record, containing)
      !record.oops_self? && (containing.nil? || record.contains?(containing))
    end

    def logs
      SessionLog.list(@dir).map { |log| log[:name] }
    rescue SystemCallError
      []
    end
  end
end
