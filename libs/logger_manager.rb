require 'logger'
require 'fileutils'

module MyApplicationDariy
  # Логер, доступний з будь-якого класу через MyApplicationDariy::LoggerManager
  class LoggerManager
    class << self
      attr_reader :logger, :error_logger

      # config - хеш з ключа 'logging' (directory, level, files), root_dir - корінь проєкту
      def init_logger(config, root_dir = Dir.pwd)
        dir = File.expand_path(config['directory'] || 'logs', root_dir)
        FileUtils.mkdir_p(dir)

        files = config['files'] || {}
        level = Logger.const_get((config['level'] || 'INFO').to_s.upcase)

        @logger = build_logger(File.join(dir, files['application_log'] || 'app.log'), level)
        @error_logger = build_logger(File.join(dir, files['error_log'] || 'error.log'), Logger::ERROR)
        @logger.info('LoggerManager') { "Логер ініціалізовано (рівень #{Logger::SEV_LABEL[level]})" }
        @logger
      end

      def initialized?
        !@logger.nil?
      end

      # Закриває файли логів (потрібно, щоб на Windows можна було видалити папку з логами)
      def close
        [@logger, @error_logger].compact.each(&:close)
        @logger = @error_logger = nil
      end

      # Інформація про успішно оброблену дію/файл
      def log_processed_file(message)
        logger&.info(caller_label) { message }
      end

      def log_debug(message)
        logger&.debug(caller_label) { message }
      end

      def log_warn(message)
        logger&.warn(caller_label) { message }
      end

      # Помилки пишуться і в загальний лог, і в окремий error.log
      def log_error(message)
        logger&.error(caller_label) { message }
        error_logger&.error(caller_label) { message }
      end

      private

      def build_logger(path, level)
        log = Logger.new(path, 'daily')
        log.level = level
        log.formatter = proc do |severity, time, progname, msg|
          "[#{time.strftime('%Y-%m-%d %H:%M:%S.%L')}] #{severity.ljust(5)} [#{Thread.current.object_id}] #{progname}: #{msg}\n"
        end
        log
      end

      def caller_label
        loc = caller_locations(2, 1)&.first
        loc ? "#{File.basename(loc.path)}:#{loc.lineno}" : 'app'
      end
    end
  end
end
