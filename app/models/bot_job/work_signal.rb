# frozen_string_literal: true

require "sqlite3"

class BotJob
  # The "work waiting" signal, kept in a machine-local SQLite file so the
  # bot's ~10s poll can answer "nothing" without touching Postgres: Neon
  # autosuspends after 5 idle minutes, and a steady poll against it (or
  # against Solid Cache, which also lives on Neon) would keep the compute
  # awake around the clock. Same reasoning as the Solid Queue database in
  # config/database.yml.
  #
  # One row: `due_at` (unix seconds, NULL = never) and a `version` bumped by
  # every set!. The signal is up while due_at <= now. A missing file or row
  # reads as up, so a fresh machine (ephemeral rootfs) checks Postgres once;
  # config/initializers/bot_job_work_signal.rb also raises it on server boot.
  #
  # The same file holds the bot's check-in (`check_in`, one row once the bot
  # has been active): `seen_at`, its last poll or job report, and
  # `busy_until`, the latest lease expiry of the last batch a poll handed it
  # (the bot works a batch to the end before it polls again). The About
  # page's service status reads both (spec api#535), again without touching
  # Postgres. A fresh machine has neither until the bot's next poll. A failed
  # check-in write is logged and never fails the bot's request.
  #
  # Assumes a single API machine, as today. Several machines would need a
  # shared signal.
  module WorkSignal
    module_function

    # Raise the signal (a job was created).
    def set!
      with_db do |db|
        db.execute("UPDATE signal SET due_at = 0, version = version + 1 WHERE id = 1")
      end
    end

    # The current state: `{ up:, version: }`.
    def read(now: Time.current)
      with_db { |db| read_signal(db, now) }
    end

    # The bot's poll: notes its check-in, then reads the signal, in one open.
    def poll(now: Time.current)
      with_db do |db|
        record_check_in(db, now)
        read_signal(db, now)
      end
    end

    # Lower the signal unless it was raised since `version` was read. With
    # `wake_at` it comes back up by itself then (a claim lease running out).
    def clear!(version:, wake_at: nil)
      with_db do |db|
        db.execute("UPDATE signal SET due_at = ? WHERE id = 1 AND version = ?", [ wake_at&.to_f, version ])
      end
    end

    # Note bot activity just now (a job report). With `busy_until`, also
    # how long the batch it was just handed may keep it busy.
    def check_in!(now: Time.current, busy_until: nil)
      with_db { |db| record_check_in(db, now, busy_until: busy_until) }
    rescue SQLite3::Exception => error
      log_check_in_failure(error)
    end

    # The bot's check-in on this machine: `{ last_seen_at:, busy_until: }`,
    # each nil until known.
    def check_in
      seen_at, busy_until = with_db { |db| db.get_first_row("SELECT seen_at, busy_until FROM check_in WHERE id = 1") }
      { last_seen_at: seen_at && Time.zone.at(seen_at), busy_until: busy_until && Time.zone.at(busy_until) }
    end

    def path
      Rails.root.join("storage", "#{Rails.env}_bot_job_signal.sqlite3").to_s
    end

    # Creates the file, table and row if missing. Run once at boot by
    # config/initializers/bot_job_work_signal.rb; with_db runs it again only
    # when the table has gone (the file was deleted).
    def setup!
      FileUtils.mkdir_p(File.dirname(path))
      db = SQLite3::Database.new(path)
      db.busy_timeout = 5000
      create_schema(db)
    ensure
      db&.close
    end

    def create_schema(db)
      db.execute("CREATE TABLE IF NOT EXISTS signal (id INTEGER PRIMARY KEY, due_at REAL, version INTEGER NOT NULL)")
      db.execute("INSERT OR IGNORE INTO signal (id, due_at, version) VALUES (1, 0, 0)")
      db.execute("CREATE TABLE IF NOT EXISTS check_in (id INTEGER PRIMARY KEY, seen_at REAL NOT NULL, busy_until REAL)")
      # A file from before busy_until (a dev machine that ran the first cut).
      columns = db.execute("PRAGMA table_info(check_in)").map { |column| column[1] }
      db.execute("ALTER TABLE check_in ADD COLUMN busy_until REAL") unless columns.include?("busy_until")
    end

    def read_signal(db, now)
      row = db.get_first_row("SELECT due_at, version FROM signal WHERE id = 1")
      return { up: true, version: nil } unless row

      due_at, version = row
      { up: !due_at.nil? && due_at <= now.to_f, version: version }
    end

    # Upserts the check-in row, keeping `busy_until` unless one is given.
    # Swallows (and logs) SQLite errors: the status must never fail a poll.
    def record_check_in(db, now, busy_until: nil)
      db.execute(<<~SQL, [ now.to_f, busy_until&.to_f ])
        INSERT INTO check_in (id, seen_at, busy_until) VALUES (1, ?1, ?2)
        ON CONFLICT (id) DO UPDATE SET seen_at = excluded.seen_at, busy_until = COALESCE(?2, busy_until)
      SQL
    rescue SQLite3::Exception => error
      raise if missing_table?(error)

      log_check_in_failure(error)
    end

    def log_check_in_failure(error)
      Rails.logger.warn("BotJob::WorkSignal: bot check-in not recorded (#{error.class}: #{error.message})")
    end

    def missing_table?(error)
      error.is_a?(SQLite3::SQLException) && error.message.include?("no such table")
    end

    def with_db
      retried = false
      begin
        db = SQLite3::Database.new(path)
        db.busy_timeout = 5000
        yield db
      rescue SQLite3::SQLException, SQLite3::CantOpenException => error
        raise if retried || error.is_a?(SQLite3::SQLException) && !missing_table?(error)

        db&.close
        db = nil
        retried = true
        setup!
        retry
      ensure
        db&.close
      end
    end
  end
end
