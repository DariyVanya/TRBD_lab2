require 'fileutils'
require 'sqlite3'

module MyApplicationDariy
  # Підключення до SQLite або MongoDB згідно з database_config.yaml
  class DatabaseConnector
    class UnsupportedDatabaseError < StandardError; end
    class ConnectionError < StandardError; end

    attr_reader :db, :db_type

    # config - повна конфігурація з AppConfigLoader (потрібні ключі 'database_config' і 'default')
    def initialize(config)
      @config = config
      @db_config = config.fetch('database_config')
      @root_dir = config.dig('default', 'root_dir') || Dir.pwd
      @db_type = @db_config['database_type'].to_s.downcase
      @db = nil
    end

    def connect_to_database
      case @db_type
      when 'sqlite' then connect_to_sqlite
      when 'mongodb' then connect_to_mongodb
      else
        raise UnsupportedDatabaseError, "Тип бази даних '#{@db_type}' не підтримується"
      end
      LoggerManager.log_processed_file("Підключено до БД (#{@db_type})")
      @db
    rescue UnsupportedDatabaseError => e
      LoggerManager.log_error(e.message)
      raise
    rescue StandardError, LoadError => e
      LoggerManager.log_error("Помилка підключення до #{@db_type}: #{e.class}: #{e.message}")
      raise ConnectionError, "Не вдалося підключитися до #{@db_type}: #{e.message}"
    end

    def connected?
      !@db.nil?
    end

    def close_connection
      return unless @db

      @db.close
      LoggerManager.log_processed_file("З'єднання з БД (#{@db_type}) закрито")
    rescue StandardError => e
      LoggerManager.log_error("Помилка закриття з'єднання #{@db_type}: #{e.message}")
    ensure
      @db = nil
    end

    private

    def connect_to_sqlite
      settings = @db_config.fetch('sqlite_database')
      path = File.expand_path(settings.fetch('db_file'), @root_dir)
      FileUtils.mkdir_p(File.dirname(path))

      @db = SQLite3::Database.new(path)
      @db.busy_timeout = settings['timeout'].to_i if settings['timeout']
      @db.results_as_hash = true
      @db.execute('PRAGMA foreign_keys = ON')
      @db
    end

    def connect_to_mongodb
      require 'mongo' unless defined?(Mongo)
      settings = @db_config.fetch('mongodb_database')
      Mongo::Logger.logger.level = Logger::WARN
      client = Mongo::Client.new(settings.fetch('uri'),
                                 database: settings.fetch('db_name'),
                                 server_selection_timeout: 3,
                                 connect_timeout: 3)
      client.database.command(ping: 1) # перевірка, що сервер реально доступний
      @db = client
    end
  end
end
