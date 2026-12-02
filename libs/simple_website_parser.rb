require 'mechanize'
require 'uri'
require 'fileutils'
require 'zlib'

module MyApplicationDariy
  # Багатопотоковий парсер сайту з технікою (смартфони, планшети, ноутбуки)
  #  1) кожна категорія обходиться у власному потоці (зі сторінками пагінації);
  #  2) сторінки окремих товарів обробляє пул з threads_count потоків через спільну чергу.
  class SimpleWebsiteParser
    attr_reader :config, :agent, :item_collection

    def initialize(config, item_collection = Cart.new)
      @full_config = config
      @config = config.fetch('web_scraping')
      @root_dir = config.dig('default', 'root_dir') || Dir.pwd
      @media_dir = File.join(@root_dir, config.dig('default', 'media_dir') || 'media')
      @item_collection = item_collection
      @agent = build_agent
      @errors = Queue.new
    end

    def start_parse
      start_page = @config.fetch('start_page')
      LoggerManager.log_processed_file("Старт парсингу: #{start_page}")
      started = Time.now

      unless check_url_response(start_page)
        LoggerManager.log_error("Стартова сторінка недоступна: #{start_page}")
        return @item_collection
      end

      product_jobs = collect_product_links
      LoggerManager.log_processed_file("Знайдено посилань на товари: #{product_jobs.size}")

      parse_products_in_threads(product_jobs)

      seconds = (Time.now - started).round(2)
      LoggerManager.log_processed_file(
        "Парсинг завершено: #{@item_collection.size} товарів за #{seconds} с, помилок: #{@errors.size}"
      )
      @item_collection
    end

    # Перевірка доступності сторінки
    def check_url_response(url)
      @agent.head(url)
      true
    rescue Mechanize::ResponseCodeError, StandardError => e
      LoggerManager.log_error("URL #{url} недоступний: #{e.message}")
      false
    end

    # Посилання на товари з однієї сторінки категорії
    def extract_products_links(page)
      page.search(@config.fetch('product_link_selector')).map do |link|
        absolute_url(link['href'])
      end.compact.uniq
    end

    # Обробка сторінки одного товару; agent - окремий для кожного потоку
    def parse_product_page(agent, category, url)
      page = agent.get(url)
      name = extract_product_name(page)
      price = extract_product_price(page)
      description = extract_product_description(page)
      image_url = extract_product_image(page)
      image_path = save_image(agent, image_url, category, name, url)

      item = Item.new(name: name, price: price, description: description,
                      category: category, image_path: image_path, url: url)
      @item_collection.add_item(item)
    rescue StandardError => e
      @errors << [url, e.message]
      LoggerManager.log_error("Помилка парсингу #{url}: #{e.class}: #{e.message}")
      nil
    end

    def extract_product_name(page)
      text_of(page, 'product_name_selector') || 'Без назви'
    end

    def extract_product_price(page)
      raw = text_of(page, 'product_price_selector').to_s
      raw.gsub(/[^\d.,]/, '').tr(',', '.').to_f
    end

    def extract_product_description(page)
      text_of(page, 'product_description_selector') || ''
    end

    def extract_product_image(page)
      node = page.at(@config.fetch('product_image_selector'))
      src = node && (node['src'] || node['href'])
      src && absolute_url(src)
    end

    private

    def build_agent
      Mechanize.new do |a|
        a.user_agent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) LabParser/1.0 (educational)'
        timeout = @config.fetch('request_timeout', 15).to_i
        a.open_timeout = timeout
        a.read_timeout = timeout
        a.max_history = 1
      end
    end

    # Кожна категорія в окремому потоці: обхід пагінації і збір посилань
    def collect_product_links
      categories = @config.fetch('categories')
      threads = categories.map do |category|
        Thread.new(category) do |cat|
          Thread.current[:links] = crawl_category(build_agent, cat['name'], absolute_url(cat['path']))
        end
      end
      threads.each(&:join)
      threads.flat_map { |t| t[:links] || [] }.uniq { |(_, url)| url }
    end

    def crawl_category(agent, category, url)
      jobs = []
      max_pages = @config.fetch('max_pages_per_category', 50).to_i
      pages = 0

      while url && pages < max_pages
        page = agent.get(url)
        pages += 1
        jobs.concat(extract_products_links(page).map { |link| [category, link] })
        next_link = page.at(@config.fetch('next_page_selector'))
        url = next_link && absolute_url(next_link['href'])
      end

      LoggerManager.log_processed_file("Категорія '#{category}': сторінок #{pages}, товарів #{jobs.size}")
      jobs
    rescue StandardError => e
      LoggerManager.log_error("Помилка обходу категорії '#{category}' (#{url}): #{e.message}")
      jobs
    end

    # Пул потоків, що забирають задачі зі спільної потокобезпечної черги
    def parse_products_in_threads(jobs)
      queue = Queue.new
      jobs.each { |job| queue << job }
      queue.close

      threads_count = [@config.fetch('threads_count', 4).to_i, 1].max
      workers = Array.new(threads_count) do |n|
        Thread.new do
          agent = build_agent
          processed = 0
          while (job = queue.pop)
            parse_product_page(agent, *job)
            processed += 1
          end
          LoggerManager.log_debug("Потік ##{n + 1} обробив #{processed} товарів")
        end
      end
      workers.each(&:join)
    end

    def save_image(agent, image_url, category, name, product_url)
      return Item::DEFAULTS[:image_path] unless image_url

      ext = File.extname(URI(image_url).path)
      ext = '.jpg' if ext.empty?
      relative = File.join('products', Cart.slug(category), "#{Cart.slug(name)}_#{Zlib.crc32(product_url) % 100_000}#{ext}")
      target = File.join(@media_dir, relative)
      FileUtils.mkdir_p(File.dirname(target))
      File.binwrite(target, agent.get_file(image_url)) unless File.exist?(target)
      File.join(File.basename(@media_dir), relative).tr('\\', '/')
    rescue StandardError => e
      LoggerManager.log_error("Не вдалося зберегти зображення #{image_url}: #{e.message}")
      Item::DEFAULTS[:image_path]
    end

    def text_of(page, selector_key)
      node = page.at(@config.fetch(selector_key))
      node&.text&.strip&.gsub(/\s+/, ' ')
    end

    def absolute_url(href)
      return nil if href.nil? || href.empty?

      URI.join(@config.fetch('start_page'), href).to_s
    end
  end
end
