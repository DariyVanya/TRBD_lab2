require_relative 'test_helper'

# Етап 3.5: DatabaseConnector (SQLite + MongoDB)
# MongoDB-тести виконуються, коли база доступна (напр. у docker compose), інакше - skip.
class TestStage35DatabaseConnector < Minitest::Test
  include MyApplicationDariy

  def setup
    @dir = TestEnv.fresh_dir("db_#{name}")
    @config = TestEnv.config_in(@dir)
    @config['database_config']['database_type'] = 'sqlite'
  end

  def test_sqlite_connect_query_and_close
    connector = DatabaseConnector.new(@config)
    db = connector.connect_to_database
    assert_kind_of SQLite3::Database, db
    assert connector.connected?
    assert_equal 1, db.execute('SELECT 1 AS one').first['one']
    assert File.exist?(File.join(@dir, @config.dig('database_config', 'sqlite_database', 'db_file')))

    connector.close_connection
    refute connector.connected?
    assert_nil connector.db
  end

  def test_close_without_connection_is_safe
    connector = DatabaseConnector.new(@config)
    connector.close_connection
    refute connector.connected?
  end

  def test_unsupported_database_type
    @config['database_config']['database_type'] = 'oracle'
    assert_raises(DatabaseConnector::UnsupportedDatabaseError) do
      DatabaseConnector.new(@config).connect_to_database
    end
  end

  def test_mongodb_unreachable_server_raises_connection_error
    @config['database_config']['database_type'] = 'mongodb'
    @config['database_config']['mongodb_database']['uri'] = 'mongodb://127.0.0.1:1'
    assert_raises(DatabaseConnector::ConnectionError) do
      DatabaseConnector.new(@config).connect_to_database
    end
  end

  def test_mongodb_connect_and_close
    @config['database_config']['database_type'] = 'mongodb'
    connector = DatabaseConnector.new(@config)
    begin
      client = connector.connect_to_database
    rescue DatabaseConnector::ConnectionError => e
      skip "MongoDB недоступна (#{e.message[0, 80]}) — запустіть через docker compose"
    end
    assert_equal @config.dig('database_config', 'mongodb_database', 'db_name'), client.database.name
    connector.close_connection
    refute connector.connected?
  end
end
