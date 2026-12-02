require_relative 'test_helper'

# Етап 3.4: багатопотоковий парсер SimpleWebsiteParser.
# Працює з локальним сайтом-фікстурою (tests/fixtures/site), тому не залежить від інтернету.
class TestStage34Parser < Minitest::Test
  include MyApplicationDariy

  def setup
    @dir = TestEnv.fresh_dir("parser_#{name}")
    @config = TestEnv.parser_config_in(@dir)
    @cart = Cart.new
    @parser = SimpleWebsiteParser.new(@config, @cart)
  end

  def test_collects_all_products_with_pagination_and_categories
    @parser.start_parse
    assert_equal 4, @cart.size, 'Phone Alpha, Beta, Gamma (2 сторінки пагінації) + Tablet Delta'
    assert_equal ['Phone Alpha', 'Phone Beta', 'Phone Gamma', 'Tablet Delta'], @cart.names.sort
    assert_equal 3, @cart.count_in_category('Смартфони')
    assert_equal 1, @cart.count_in_category('Планшети')
  end

  def test_extracts_fields_with_selectors_from_config
    @parser.start_parse
    beta = @cart.find_by_name('Phone Beta')
    assert_in_delta 349.50, beta.price
    assert_equal 'OLED, 5G', beta.description
    assert_equal "#{TestEnv.fixture_site_url}/product/2.html", beta.url
  end

  def test_downloads_images_to_media_dir
    @parser.start_parse
    @cart.each do |item|
      assert_match %r{\Amedia/products/}, item.image_path
      assert File.exist?(File.join(@dir, item.image_path)), "немає файлу #{item.image_path}"
    end
    tablet = @cart.find_by_name('Tablet Delta')
    assert_includes File.binread(File.join(@dir, tablet.image_path)), 'fixture-tablet'
  end

  def test_broken_product_page_does_not_stop_parsing
    @parser.start_parse
    refute @cart.find_by_name('Broken'), 'сторінка 404 не повинна стати товаром'
    err_log = File.read(File.join(TMP_ROOT, 'logs_root', 'logs', 'error.log'), encoding: 'UTF-8')
    assert_includes err_log, '/product/404.html'
  end

  def test_uses_multiple_threads
    thread_ids = Queue.new
    @cart.define_singleton_method(:add_item) do |item|
      thread_ids << Thread.current.object_id
      super(item)
    end
    @parser.start_parse
    ids = Array.new(thread_ids.size) { thread_ids.pop }
    refute_includes ids, Thread.main.object_id, 'товари мають оброблятися не в головному потоці'
  end

  def test_unavailable_start_page_returns_empty_collection
    @config['web_scraping']['start_page'] = 'http://127.0.0.1:1/'
    result = SimpleWebsiteParser.new(@config, @cart).start_parse
    assert_same @cart, result
    assert_empty @cart.items
  end
end
