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
  # has polled): the time of its last claim, which the About page's service
  # status reads (spec api#535), again without touching Postgres. A fresh
  # machine has none until the bot's next poll.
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
      with_db do |db|
        row = db.get_first_row("SELECT due_at, version FROM signal WHERE id = 1")
        next { up: true, version: nil } unless row

        due_at, version = row
        { up: !due_at.nil? && due_at <= now.to_f, version: version }
      end
    end

    # Lower the signal unless it was raised since `version` was read. With
    # `wake_at` it comes back up by itself then (a claim lease running out).
    def clear!(version:, wake_at: nil)
      with_db do |db|
        db.execute("UPDATE signal SET due_at = ? WHERE id = 1 AND version = ?", [ wake_at&.to_f, version ])
      end
    end

    # Note that the bot polled for work just now.
    def check_in!(now: Time.current)
      with_db do |db|
        db.execute("INSERT OR REPLACE INTO check_in (id, seen_at) VALUES (1, ?)", [ now.to_f ])
      end
    end

    # When the bot last polled on this machine, or nil before it has.
    def last_check_in_at
      seen_at = with_db { |db| db.get_first_value("SELECT seen_at FROM check_in WHERE id = 1") }
      seen_at && Time.zone.at(seen_at)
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
      db.execute("CREATE TABLE IF NOT EXISTS check_in (id INTEGER PRIMARY KEY, seen_at REAL NOT NULL)")
    end

    def with_db
      retried = false
      begin
        db = SQLite3::Database.new(path)
        db.busy_timeout = 5000
        yield db
      rescue SQLite3::SQLException, SQLite3::CantOpenException => error
        raise if retried || error.is_a?(SQLite3::SQLException) && !error.message.include?("no such table")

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
