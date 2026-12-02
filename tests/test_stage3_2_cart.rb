require_relative 'test_helper'

# Етап 3.2: Cart (ItemCollection) + модуль ItemContainer
class TestStage32Cart < Minitest::Test
  include MyApplicationDariy

  def setup
    @cart = Cart.new
    @phone = Item.new(name: 'Phone A', price: 300, category: 'Смартфони')
    @tablet = Item.new(name: 'Tablet B', price: 500, category: 'Планшети')
    @laptop = Item.new(name: 'Laptop C', price: 1000, category: 'Ноутбуки')
    [@phone, @tablet, @laptop].each { |i| @cart.add_item(i) }
    @dir = TestEnv.fresh_dir("cart_#{name}")
  end

  def test_item_container_is_mixed_in
    assert_includes Cart.ancestors, ItemContainer::InstanceMethods
    assert_includes Cart.singleton_class.ancestors, ItemContainer::ClassMethods
    assert_includes Cart.ancestors, Enumerable
  end

  def test_add_remove_delete
    assert_equal 3, @cart.size
    assert_same @phone, @cart.remove_item(@phone)
    assert_equal 2, @cart.size
    assert_nil @cart.remove_item(@phone)
    assert_equal 2, @cart.delete_items
    assert_empty @cart.items
  end

  def test_add_item_is_thread_safe
    cart = Cart.new
    Array.new(10) { Thread.new { 50.times { cart.add_item(Item.new(price: 1)) } } }.each(&:join)
    assert_equal 500, cart.size
  end

  def test_class_info_and_object_counter
    assert_match(/Cart.*1\.0\.0/, Cart.class_info)
    before = Cart.objects_count
    2.times { Cart.new }
    assert_equal before + 2, Cart.objects_count
  end

  def test_show_all_items_via_method_missing
    assert_respond_to @cart, :show_all_items
    out, = capture_io { @cart.show_all_items }
    assert_includes out, 'Phone A'
    assert_includes out, 'Laptop C'
    assert_raises(NoMethodError) { @cart.unknown_method }
  end

  def test_generate_test_items
    @cart.generate_test_items(4)
    assert_equal 7, @cart.size
  end

  def test_enumerable_based_methods
    assert_equal ['Phone A', 'Tablet B', 'Laptop C'], @cart.names
    assert_equal [@phone], @cart.by_category('Смартфони')
    assert_equal 2, @cart.without_category('Смартфони').size
    assert_same @tablet, @cart.find_by_name('tablet')
    assert_in_delta 1800.0, @cart.total_price
    assert_in_delta 600.0, @cart.average_price
    assert @cart.all_priced?
    assert @cart.any_more_expensive_than?(900)
    assert @cart.none_free?
    assert_equal 1, @cart.count_in_category('Ноутбуки')
    assert_equal [@phone, @tablet, @laptop], @cart.sorted_by_price
    assert_equal %w[Смартфони Планшети Ноутбуки], @cart.categories
    @cart.add_item(Item.new(name: 'Phone A', price: 1))
    assert_equal 3, @cart.unique_items.size
  end

  def test_save_to_file
    path = @cart.save_to_file(File.join(@dir, 'items.txt'))
    assert_equal 3, File.readlines(path, encoding: 'UTF-8').size
  end

  def test_save_to_json
    data = JSON.parse(File.read(@cart.save_to_json(File.join(@dir, 'items.json')), encoding: 'UTF-8'))
    assert_equal 3, data.size
    assert_equal 'Phone A', data.first['name']
  end

  def test_save_to_csv
    rows = CSV.read(@cart.save_to_csv(File.join(@dir, 'items.csv')), headers: true, encoding: 'bom|utf-8')
    assert_equal 3, rows.size
    assert_equal Item::ATTRIBUTES.map(&:to_s), rows.headers
    assert_equal 'Tablet B', rows[1]['name']
  end

  def test_save_to_yml_one_file_per_item_in_category_dirs
    @cart.add_item(Item.new(name: 'Phone A', price: 999, category: 'Смартфони')) # однакова назва
    files = @cart.save_to_yml(File.join(@dir, 'products'))
    assert_equal 4, files.uniq.size, 'товари з однаковою назвою не перезаписують один одного'
    assert File.directory?(File.join(@dir, 'products', 'смартфони'))

    data = YAML.load_file(files.first)
    category = data['categories'].first
    assert_equal 'Смартфони', category['name']
    assert_equal %w[name price description media url], category['products'].first.keys
  end
end
