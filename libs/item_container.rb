module MyApplicationDariy
  # Домішка для класів-колекцій товарів
  module ItemContainer
    # Методи класу
    module ClassMethods
      def class_info
        version = const_defined?(:VERSION) ? const_get(:VERSION) : 'n/a'
        "#{name} (версія #{version})"
      end

      # Лічильник створених об'єктів класу
      def objects_count
        @objects_count ||= 0
      end

      def increment_objects_count
        @objects_count = objects_count + 1
      end

      def reset_objects_count
        @objects_count = 0
      end
    end

    # Методи екземпляра
    module InstanceMethods
      def add_item(item)
        items_mutex.synchronize { @items << item }
        LoggerManager.log_processed_file("Додано товар у колекцію: #{item.name}")
        item
      end

      def remove_item(item)
        removed = items_mutex.synchronize { @items.delete(item) }
        if removed
          LoggerManager.log_processed_file("Видалено товар з колекції: #{item.name}")
        else
          LoggerManager.log_warn("Спроба видалити відсутній товар: #{item&.name}")
        end
        removed
      end

      def delete_items
        count = items_mutex.synchronize do
          size = @items.size
          @items.clear
          size
        end
        LoggerManager.log_processed_file("Видалено всі товари з колекції (#{count} шт.)")
        count
      end

      # show_all_items обробляється динамічно
      def method_missing(method_name, *args, &block)
        if method_name == :show_all_items
          LoggerManager.log_processed_file("Виведення всіх товарів (#{@items.size} шт.)")
          @items.each_with_index { |item, i| puts "#{i + 1}. #{item.info}" }
          @items.size
        else
          super
        end
      end

      def respond_to_missing?(method_name, include_private = false)
        method_name == :show_all_items || super
      end

      private

      def items_mutex
        @items_mutex ||= Mutex.new
      end
    end

    def self.included(class_instance)
      class_instance.extend(ClassMethods)
      class_instance.include(InstanceMethods)
    end
  end
end
