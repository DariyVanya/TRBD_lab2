require_relative 'test_helper'

# Етап 3.6: Engine - повний прогін на локальному сайті-фікстурі
class TestStage36Engine < Minitest::Test
  include MyApplicationDariy

  ALL_ON = { run_website_parser: 1, run_save_to_csv: 1, run_save_to_json: 1,
             run_save_to_yaml: 1, run_save_to_sqlite: 1, run_save_to_mongodb: 0 }.freeze

  def setup
    @dir = TestEnv.fresh_dir("engine_#{name}")
    @config = TestEnv.parser_config_in(@dir)
    @config['database_config']['database_type'] = 'sqlite'
    @config['archive_sender']['enabled'] = false
  end

  def run_engine(params)
    engine = Engine.new(@config)
    archive = nil
    capture_io { archive = engine.run(params) }
    [engine, archive]
  ensure
    # Engine переініціалізує логер у своїй папці - повертаємо тестовий
    TestEnv.instance_variable_set(:@logger_ready, false)
    LoggerManager.close
    TestEnv.init_test_logger
  end

  def out(*parts)
    File.join(@dir, *parts)
  end

  def test_full_run_creates_all_outputs
    engine, archive = run_engine(ALL_ON)

    assert_equal 4, engine.item_collection.size
    assert File.exist?(out('output', 'products.csv'))
    assert File.exist?(out('output', 'products.json'))
    assert File.exist?(out('output', 'products.txt'))
    assert_equal 3, Dir.glob(out('config', 'yaml_config', 'products', 'смартфони', '*.yaml')).size
    assert File.exist?(out('logs', 'app.log'))

    db = SQLite3::Database.new(out('db', 'local_database.sqlite'))
    assert_equal 4, db.get_first_value('SELECT COUNT(*) FROM products')
    assert_in_delta 520.0, db.get_first_value("SELECT price FROM products WHERE name = 'Tablet Delta'")
    db.close

    assert archive && File.exist?(archive), 'має бути створений ZIP-архів'
    entries = Zip::File.open(archive) { |zip| zip.entries.map(&:name) }
    assert_includes entries, 'output/products.csv'
    assert entries.any? { |e| e.start_with?('media/products/') }, 'архів містить зображення'
  end

  def test_repeated_run_does_not_duplicate_sqlite_rows
    2.times { run_engine(run_website_parser: 1, run_save_to_sqlite: 1) }
    db = SQLite3::Database.new(out('db', 'local_database.sqlite'))
    assert_equal 4, db.get_first_value('SELECT COUNT(*) FROM products')
    db.close
  end

  def test_only_enabled_methods_are_executed
    engine, = run_engine(run_website_parser: 0, run_save_to_json: 1)
    assert File.exist?(out('output', 'products.json'))
    refute File.exist?(out('output', 'products.csv'))
    assert_equal 10, engine.item_collection.size, 'без парсера зберігаються згенеровані тестові товари'
  end

  def test_unknown_method_and_failing_method_do_not_crash
    @config['database_config']['mongodb_database']['uri'] = 'mongodb://127.0.0.1:1'
    engine = Engine.new(@config)
    output, = capture_io { engine.run_methods(run_unknown_method: 1, run_save_to_mongodb: 1, run_save_to_json: 1) }
    assert_includes output, 'run_unknown_method не знайдено'
    assert_includes output, 'помилка у run_save_to_mongodb'
    assert File.exist?(out('output', 'products.json')), 'наступні методи виконуються після помилки'
  end

  def test_class_level_run
    archive = nil
    capture_io { archive = Engine.run({ run_save_to_csv: 1 }, @config) }
    assert File.exist?(archive)
  ensure
    TestEnv.instance_variable_set(:@logger_ready, false)
    LoggerManager.close
    TestEnv.init_test_logger
  end

  def test_mongodb_save_when_available
    @config['database_config']['database_type'] = 'mongodb'
    begin
      DatabaseConnector.new(@config).tap(&:connect_to_database).close_connection
    rescue DatabaseConnector::ConnectionError
      skip 'MongoDB недоступна — запустіть через docker compose'
    end
    engine, = run_engine(run_website_parser: 1, run_save_to_mongodb: 1)
    client = DatabaseConnector.new(@config).connect_to_database
    urls = engine.item_collection.map(&:url)
    assert_equal 4, client[:products].count(url: { '$in' => urls })
    client.close
  end
end
