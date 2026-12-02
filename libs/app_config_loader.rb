require 'yaml'
require 'erb'
require 'json'

module MyApplicationDariy
  # Завантаження параметрів додатку з YAML файлів та автоматичне підключення бібліотек
  class AppConfigLoader
    # Системні (стандартні та сторонні) бібліотеки, які потрібні додатку
    SYSTEM_LIBS = %w[
      date json csv yaml erb logger fileutils uri net/http securerandom
      nokogiri mechanize faker sqlite3 zip sidekiq pony
    ].freeze

    # Опціональні бібліотеки: якщо їх немає, додаток працює без відповідного функціоналу
    OPTIONAL_LIBS = %w[mongo].freeze

    LIBS_DIR = File.expand_path(__dir__)

    class << self
      attr_reader :config_data, :loaded_libs

      # Завантажує основний конфіг + всі YAML з yaml_dir, за наявності блоку - передає дані в нього
      def config(default_config_path, yaml_dir = nil)
        @config_data = load_default_config(default_config_path)

        yaml_dir ||= File.join(@config_data.dig('default', 'root_dir'), @config_data.dig('default', 'yaml_dir'))
        load_config(yaml_dir)

        yield(@config_data) if block_given?
        @config_data
      end

      # Виводить завантажені дані у форматі JSON
      def pretty_print_config_data
        puts JSON.pretty_generate(@config_data || {})
      end

      # Підключає системні бібліотеки та всі *.rb файли з директорії libs
      def load_libs
        @loaded_libs ||= []

        SYSTEM_LIBS.each { |lib| require lib }
        OPTIONAL_LIBS.each do |lib|
          require lib
        rescue LoadError
          @missing_libs ||= []
          warn "[AppConfigLoader] Опціональна бібліотека '#{lib}' не встановлена — пропускаю" unless @missing_libs.include?(lib)
          @missing_libs << lib
        end

        Dir.glob(File.join(LIBS_DIR, '*.rb')).sort.each do |file|
          name = File.basename(file, '.rb')
          next if @loaded_libs.include?(name) || File.expand_path(file) == File.expand_path(__FILE__)

          require_relative name
          @loaded_libs << name
        end
        @loaded_libs
      end

      private

      # Основний конфіг обробляється через ERB (динамічні значення), потім YAML
      def load_default_config(path)
        erb = ERB.new(File.read(path, encoding: 'UTF-8'))
        erb.filename = File.expand_path(path) # щоб __FILE__ всередині шаблону вказував на сам yaml
        YAML.safe_load(erb.result, aliases: true) || {}
      end

      # Завантажує всі YAML файли з директорії (без підкаталогів) і зливає їх у config_data.
      # ERB дозволяє підставляти змінні середовища (напр. адреси MongoDB/Redis у Docker).
      def load_config(dir)
        Dir.glob(File.join(dir, '*.{yaml,yml}')).sort.each do |file|
          data = YAML.safe_load(ERB.new(File.read(file, encoding: 'UTF-8')).result, aliases: true)
          @config_data.merge!(data) if data.is_a?(Hash)
        end
      end
    end
  end
end
