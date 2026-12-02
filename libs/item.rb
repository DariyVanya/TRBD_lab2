require 'faker'

module MyApplicationDariy
  # Одиниця техніки (смартфон, планшет, ноутбук), зібрана з сайту
  class Item
    include Comparable

    ATTRIBUTES = %i[name price description category image_path url].freeze

    DEFAULTS = {
      name: 'Без назви',
      price: 0.0,
      description: 'Опис відсутній',
      category: 'Без категорії',
      image_path: 'media/no_image.png',
      url: ''
    }.freeze

    attr_accessor(*ATTRIBUTES)

    def initialize(params = {})
      params = (params || {}).transform_keys(&:to_sym)
      DEFAULTS.each do |attr, default|
        value = params.key?(attr) && !params[attr].nil? ? params[attr] : default
        instance_variable_set("@#{attr}", value)
      end

      yield(self) if block_given?

      LoggerManager.log_processed_file("Створено Item: #{@name} (#{@category}, #{@price})")
    end

    # Рядок з усіма атрибутами, без прив'язки до конкретних назв
    def to_s
      instance_variables.map { |var| "#{var.to_s.delete('@')}: #{instance_variable_get(var)}" }.join(', ')
    rescue StandardError => e
      LoggerManager.log_error("Помилка формування інформації про Item: #{e.message}")
      "Item(помилка: #{e.message})"
    end

    alias_method :info, :to_s

    # Хеш атрибутів, зібраний динамічно з instance_variables
    def to_h
      instance_variables.each_with_object({}) do |var, hash|
        hash[var.to_s.delete('@').to_sym] = instance_variable_get(var)
      end
    end

    def inspect
      "#<#{self.class.name} #{to_h.map { |k, v| "#{k}=#{v.inspect}" }.join(' ')}>"
    end

    # Зміна атрибутів через блок
    def update
      yield(self) if block_given?
      LoggerManager.log_processed_file("Оновлено Item: #{@name}")
      self
    end

    # Порівняння товарів за ціною
    def <=>(other)
      return nil unless other.is_a?(Item)

      price.to_f <=> other.price.to_f
    end

    # Item з фіктивними даними (Faker)
    def self.generate_fake
      category = %w[Смартфони Планшети Ноутбуки].sample
      brand = Faker::Device.manufacturer
      new(
        name: "#{brand} #{Faker::Device.model_name}",
        price: Faker::Commerce.price(range: 100.0..2500.0),
        description: "#{Faker::Device.platform}, #{Faker::Lorem.sentence(word_count: 5)}",
        category: category,
        image_path: "media/fake/#{Faker::Internet.slug}.png",
        url: Faker::Internet.url(host: 'example.com')
      )
    end
  end
end
