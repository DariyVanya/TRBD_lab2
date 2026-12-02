module MyApplicationDariy
  # Набір прапорців, які визначають, які дії виконує Engine
  class Configurator
    DEFAULT_CONFIG = {
      run_website_parser: 0,  # Запуск розбору сайту
      run_save_to_csv: 0,     # Збереження даних в CSV форматі
      run_save_to_json: 0,    # Збереження даних в JSON форматі
      run_save_to_yaml: 0,    # Збереження даних в YAML форматі
      run_save_to_sqlite: 0,  # Збереження даних в базі даних SQLite
      run_save_to_mongodb: 0  # Збереження даних в базі даних MongoDB
    }.freeze

    attr_reader :config

    def initialize
      @config = DEFAULT_CONFIG.dup
    end

    # Оновлює лише існуючі ключі, на невідомі - попередження в консоль
    def configure(overrides = {})
      (overrides || {}).each do |key, value|
        key = key.to_sym
        if @config.key?(key)
          @config[key] = value
        else
          warn "[Configurator] Попередження: невідомий параметр '#{key}' проігноровано"
        end
      end
      @config
    end

    def self.available_methods
      DEFAULT_CONFIG.keys
    end
  end
end
