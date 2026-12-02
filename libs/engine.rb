require 'fileutils'
require 'zip'

module MyApplicationDariy
  # Головний клас: конфігурація, логування, БД, виконання дій за прапорцями Configurator
  class Engine
    attr_reader :config, :item_collection

    DEFAULT_CONFIG_PATH = File.expand_path('../config/default_config.yaml', __dir__)

    def self.run(config_params, config = nil)
      new(config).run(config_params)
    end

    def initialize(config = nil)
      @config = config
      @item_collection = Cart.new
      @db_connector = nil
      @created_files = []
    end

    def load_config(path = DEFAULT_CONFIG_PATH)
      @config = AppConfigLoader.config(path)
      puts "Конфігурацію успішно завантажено (#{@config.keys.join(', ')})"
      @config
    end

    def run(config_params)
      load_config if @config.nil?
      initialize_logging
      LoggerManager.log_processed_file("Engine запущено з параметрами: #{config_params}")

      connect_database
      run_methods(config_params)
      archive_results
    rescue StandardError => e
      LoggerManager.log_error("Критична помилка Engine: #{e.class}: #{e.message}")
      puts "Помилка виконання: #{e.message}"
      raise
    ensure
      @db_connector&.close_connection
      LoggerManager.log_processed_file('Engine завершив роботу')
    end

    # Викликає методи, для яких у config_params значення 1
    def run_methods(config_params)
      config_params.each do |method_name, enabled|
        next unless enabled.to_i == 1

        unless respond_to?(method_name)
          puts "Метод #{method_name} не знайдено — пропускаю"
          LoggerManager.log_error("Метод #{method_name} не знайдено в Engine")
          next
        end

        begin
          puts "-> #{method_name}"
          public_send(method_name)
          LoggerManager.log_processed_file("Метод #{method_name} виконано")
        rescue StandardError => e
          puts "   помилка у #{method_name}: #{e.message}"
          LoggerManager.log_error("Помилка у #{method_name}: #{e.class}: #{e.message}")
        end
      end
    end

    # ---------- Методи, що вмикаються через Configurator ----------

    def run_website_parser
      parser = SimpleWebsiteParser.new(@config, @item_collection)
      parser.start_parse
      puts "   зібрано товарів: #{@item_collection.size} " \
           "(#{@item_collection.categories.map { |c| "#{c}: #{@item_collection.count_in_category(c)}" }.join(', ')})"
    end

    def run_save_to_csv
      register(ensure_items.save_to_csv(output_path('products.csv')))
    end

    def run_save_to_json
      register(ensure_items.save_to_json(output_path('products.json')))
      register(@item_collection.save_to_file(output_path('products.txt')))
    end

    def run_save_to_yaml
      dir = File.join(root_dir, @config.dig('default', 'yaml_dir'), 'products')
      ensure_items.save_to_yml(dir)
      register(dir)
    end

    def run_save_to_sqlite
      connector = @db_connector&.db_type == 'sqlite' ? @db_connector : open_connector('sqlite')
      db = connector.db
      db.execute(<<~SQL)
        CREATE TABLE IF NOT EXISTS products (
          id          INTEGER PRIMARY KEY AUTOINCREMENT,
          name        TEXT NOT NULL,
          price       REAL,
          description TEXT,
          category    TEXT,
          image_path  TEXT,
          url         TEXT UNIQUE,
          scraped_at  TEXT
        )
      SQL
      now = Time.now.strftime('%Y-%m-%d %H:%M:%S')
      db.transaction do
        ensure_items.each do |item|
          db.execute(<<~SQL, [item.name, item.price.to_f, item.description, item.category, item.image_path, item.url, now])
            INSERT INTO products (name, price, description, category, image_path, url, scraped_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(url) DO UPDATE SET
              name = excluded.name, price = excluded.price, description = excluded.description,
              category = excluded.category, image_path = excluded.image_path, scraped_at = excluded.scraped_at
          SQL
        end
      end
      total = db.get_first_value('SELECT COUNT(*) FROM products')
      puts "   у таблиці products записів: #{total}"
      LoggerManager.log_processed_file("SQLite: збережено #{@item_collection.size} товарів, всього в таблиці #{total}")
      register(File.expand_path(@config.dig('database_config', 'sqlite_database', 'db_file'), root_dir))
    ensure
      connector.close_connection if connector && !connector.equal?(@db_connector)
    end

    def run_save_to_mongodb
      connector = @db_connector&.db_type == 'mongodb' ? @db_connector : open_connector('mongodb')
      collection = connector.db[:products]
      ensure_items.each do |item|
        collection.update_one({ url: item.url }, { '$set' => item.to_h }, upsert: true)
      end
      LoggerManager.log_processed_file("MongoDB: збережено #{@item_collection.size} товарів")
    ensure
      connector.close_connection if connector && !connector.equal?(@db_connector)
    end

    private

    def initialize_logging
      LoggerManager.init_logger(@config.fetch('logging'), root_dir)
    end

    def connect_database
      @db_connector = DatabaseConnector.new(@config)
      @db_connector.connect_to_database
    rescue StandardError => e
      puts "Не вдалося підключитися до основної БД: #{e.message}"
      @db_connector = nil
    end

    # Окремий конектор для іншого типу БД (копія конфігу зі зміненим database_type)
    def open_connector(type)
      cfg = Marshal.load(Marshal.dump(@config))
      cfg['database_config']['database_type'] = type
      connector = DatabaseConnector.new(cfg)
      connector.connect_to_database
      connector
    end

    # Якщо парсер не запускався, для збереження генеруються тестові дані
    def ensure_items
      if @item_collection.empty?
        LoggerManager.log_warn('Колекція порожня — генерую тестові товари')
        @item_collection.generate_test_items(10)
      end
      @item_collection
    end

    def archive_results
      return puts('Немає файлів для архівації') if @created_files.empty?

      archive_dir = File.join(root_dir, @config.dig('default', 'archive_dir') || 'archive')
      FileUtils.mkdir_p(archive_dir)
      archive_path = File.join(archive_dir, "results_#{Time.now.strftime('%Y%m%d_%H%M%S')}.zip")

      Zip::File.open(archive_path, create: true) do |zip|
        (@created_files + [media_dir]).uniq.each { |path| add_to_zip(zip, path) }
      end
      puts "Архів створено: #{archive_path}"
      LoggerManager.log_processed_file("Створено архів #{archive_path}")
      send_archive(archive_path)
      archive_path
    rescue StandardError => e
      LoggerManager.log_error("Помилка архівації: #{e.message}")
      puts "Помилка архівації: #{e.message}"
      nil
    end

    def add_to_zip(zip, path)
      return unless File.exist?(path)

      if File.directory?(path)
        Dir.glob(File.join(path, '**', '*')).select { |f| File.file?(f) }.each { |f| add_to_zip(zip, f) }
      else
        entry = path.sub("#{root_dir}/", '')
        zip.add(entry, path) unless zip.find_entry(entry)
      end
    end

    # Постановка фонової задачі Sidekiq на відправку архіву
    def send_archive(archive_path)
      settings = @config['archive_sender'] || {}
      unless settings['enabled']
        puts 'Відправку архіву вимкнено (archive_sender.enabled: false)'
        return
      end

      ArchiveSender.configure_redis(settings['redis_url'])
      job_id = ArchiveSender.perform_async(archive_path, settings)
      puts "Задачу відправки архіву поставлено в чергу Sidekiq (jid=#{job_id})"
      LoggerManager.log_processed_file("ArchiveSender поставлено в чергу, jid=#{job_id}")
    rescue StandardError => e
      puts "Не вдалося поставити задачу в Sidekiq (Redis недоступний?): #{e.message}"
      LoggerManager.log_error("Sidekiq/Redis: #{e.class}: #{e.message}")
    end

    def register(path)
      @created_files << path
      path
    end

    def output_path(file)
      File.join(root_dir, @config.dig('default', 'output_dir') || 'output', file)
    end

    def media_dir
      File.join(root_dir, @config.dig('default', 'media_dir') || 'media')
    end

    def root_dir
      @config.dig('default', 'root_dir') || Dir.pwd
    end
  end
end
