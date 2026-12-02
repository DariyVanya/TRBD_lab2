require_relative 'test_helper'

# Етап 3.1: клас Item
class TestStage31Item < Minitest::Test
  include MyApplicationDariy

  def setup
    @item = Item.new(name: 'Товар 1', price: 150) do |i|
      i.description = 'Це опис товару 1'
      i.category = 'Смартфони'
    end
  end

  def test_has_at_least_five_attributes_including_image_path
    assert_operator Item::ATTRIBUTES.size, :>=, 5
    assert_includes Item::ATTRIBUTES, :image_path
    Item::ATTRIBUTES.each do |attr|
      assert_respond_to @item, attr
      assert_respond_to @item, "#{attr}="
    end
  end

  def test_initialize_with_hash_and_block
    assert_equal 'Товар 1', @item.name
    assert_equal 150, @item.price
    assert_equal 'Смартфони', @item.category
    assert_equal 'Це опис товару 1', @item.description
  end

  def test_default_values
    item = Item.new
    Item::DEFAULTS.each { |attr, value| assert_equal value, item.public_send(attr) }
  end

  def test_string_keys_are_accepted
    assert_equal 'X', Item.new('name' => 'X').name
  end

  def test_to_s_and_info_alias
    assert_includes @item.to_s, 'name: Товар 1'
    assert_includes @item.to_s, 'price: 150'
    assert_equal @item.to_s, @item.info
    assert_equal :to_s, Item.instance_method(:info).original_name, 'info має бути alias_method для to_s'
  end

  def test_to_h_is_dynamic
    assert_equal Item::ATTRIBUTES.sort, @item.to_h.keys.sort
    @item.instance_variable_set(:@color, 'black')
    assert_equal 'black', @item.to_h[:color], 'to_h не повинен залежати від конкретних назв атрибутів'
  end

  def test_inspect
    assert_match(/\A#<MyApplicationDariy::Item name="Товар 1"/, @item.inspect)
  end

  def test_update_with_block
    result = @item.update do |i|
      i.name = 'Новий товар'
      i.price = 100
    end
    assert_same @item, result
    assert_equal ['Новий товар', 100], [@item.name, @item.price]
  end

  def test_generate_fake
    fake = Item.generate_fake
    assert_kind_of Item, fake
    refute_empty fake.name
    assert_operator fake.price, :>, 0
  end

  def test_comparable_by_price
    cheap = Item.new(price: 10)
    expensive = Item.new(price: 20)
    assert_operator cheap, :<, expensive
    assert_equal expensive, [cheap, expensive].max
    assert cheap.between?(Item.new(price: 5), expensive)
  end

  def test_creation_is_logged
    Item.new(name: 'LogCheckPhone')
    log = File.read(File.join(TMP_ROOT, 'logs_root', 'logs', 'app.log'), encoding: 'UTF-8')
    assert_includes log, 'LogCheckPhone'
  end
end
