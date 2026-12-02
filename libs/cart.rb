require 'json'
require 'csv'
require 'yaml'
require 'fileutils'
require_relative 'item_container'
require_relative 'item'

module MyApplicationDariy
  # Колекція товарів зі збереженням у txt/JSON/CSV/YAML
  class Cart
    include ItemContainer
    include Enumerable

    VERSION = '1.0.0'.freeze

    attr_reader :items

    def initialize(items = [])
      @items = []
      @items_mutex = Mutex.new
      items.each { |item| add_item(item) }
      self.class.increment_objects_count
      LoggerManager.log_processed_file("Створено колекцію #{self.class.name} ##{self.class.objects_count}")
    end

    def each(&block)
      return enum_for(:each) unless block_given?

      @items.each(&block)
      self
    end

    def size
      @items.size
    end
    alias length size

    def empty?
      @items.empty?
    end

    # ---------- Збереження ----------

    def save_to_file(path)
      write_with_log(path, 'TXT') do |file|
        each_with_index { |item, i| file.puts("#{i + 1}. #{item.to_s}") }
      end
    end

    def save_to_json(path)
      write_with_log(path, 'JSON') do |file|
        file.write(JSON.pretty_generate(map(&:to_h)))
      end
    end

    def save_to_csv(path)
      headers = Item::ATTRIBUTES
      write_with_log(path, 'CSV') do |file|
        file.write("﻿") # BOM, щоб Excel коректно показав кирилицю
        csv = CSV.new(file)
        csv << headers
        each { |item| csv << headers.map { |h| item.to_h[h] } }
      end
    end

    # Кожен товар - в окремому YAML файлі, у підкаталозі своєї категорії
    def save_to_yml(dir)
      FileUtils.mkdir_p(dir)
      used = Hash.new(0)
      saved = each.map do |item|
        category_dir = File.join(dir, self.class.slug(item.category))
        FileUtils.mkdir_p(category_dir)
        base = File.join(category_dir, self.class.slug(item.name))
        used[base] += 1 # товари з однаковою назвою не перезаписують один одного
        path = used[base] == 1 ? "#{base}.yaml" : "#{base}_#{used[base]}.yaml"
        data = {
          'categories' => [{
            'name' => item.category,
            'products' => [{
              'name' => item.name,
              'price' => item.price,
              'description' => item.description,
              'media' => item.image_path,
              'url' => item.url
            }]
          }]
        }
        File.write(path, data.to_yaml, encoding: 'UTF-8')
        path
      end
      LoggerManager.log_processed_file("Збережено #{saved.size} YAML файлів у #{dir}")
      saved
    rescue StandardError => e
      LoggerManager.log_error("Помилка збереження YAML у #{dir}: #{e.message}")
      raise
    end

    # ---------- Тестові дані ----------

    def generate_test_items(count = 5)
      count.times { add_item(Item.generate_fake) }
      LoggerManager.log_processed_file("Згенеровано #{count} тестових товарів")
      self
    end

    # ---------- Методи на основі Enumerable ----------

    def names                       # map
      map(&:name)
    end

    def by_category(category)       # select
      select { |item| item.category == category }
    end

    def without_category(category)  # reject
      reject { |item| item.category == category }
    end

    def find_by_name(text)          # find
      find { |item| item.name.to_s.downcase.include?(text.to_s.downcase) }
    end

    def total_price                 # reduce
      reduce(0.0) { |sum, item| sum + item.price.to_f }.round(2)
    end

    def average_price
      empty? ? 0.0 : (total_price / size).round(2)
    end

    def all_priced?                 # all?
      all? { |item| item.price.to_f.positive? }
    end

    def any_more_expensive_than?(price) # any?
      any? { |item| item.price.to_f > price }
    end

    def none_free?                  # none?
      none? { |item| item.price.to_f.zero? }
    end

    def count_in_category(category) # count
      count { |item| item.category == category }
    end

    def sorted_by_price             # sort (через Comparable в Item)
      sort
    end

    def unique_items                # uniq
      to_a.uniq(&:name)
    end

    def categories
      map(&:category).uniq
    end

    def self.slug(text)
      text.to_s.downcase.gsub(/[^\p{L}\p{N}]+/, '_').gsub(/\A_+|_+\z/, '')[0, 80]
    end

    private

    def write_with_log(path, format)
      FileUtils.mkdir_p(File.dirname(path))
      File.open(path, 'w:UTF-8') { |file| yield file }
      LoggerManager.log_processed_file("Збережено #{size} товарів у #{format}: #{path}")
      path
    rescue StandardError => e
      LoggerManager.log_error("Помилка збереження #{format} (#{path}): #{e.message}")
      raise
    end
  end
end
