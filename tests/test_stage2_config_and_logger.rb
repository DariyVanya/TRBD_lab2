require_relative 'test_helper'

# Етап 2: YAML-конфіги, AppConfigLoader, LoggerManager
class TestStage2ConfigAndLogger < Minitest::Test
  include MyApplicationDariy

  def test_load_libs_requires_local_libraries_once
    libs = AppConfigLoader.load_libs
    %w[item cart item_container configurator database_connector simple_website_parser engine logger_manager]
      .each { |lib| assert_includes libs, lib }
    assert_equal libs.size, AppConfigLoader.load_libs.size, 'повторний виклик не повинен дублювати бібліотеки'
    assert defined?(Nokogiri) && defined?(Mechanize) && defined?(SQLite3), 'системні бібліотеки підключено'
  end

  def test_default_config_root_dir_is_computed_by_erb
    config = TestEnv.project_config
    assert_equal PROJECT_ROOT, File.expand_path(config.dig('default', 'root_dir'))
    assert_equal 'config/yaml_config', config.dig('default', 'yaml_dir')
    assert_equal 'media', config.dig('default', 'media_dir')
  end

  def test_all_yaml_files_are_merged
    config = TestEnv.project_config
    %w[default web_scraping logging database_config run_config archive_sender].each do |key|
      assert config.key?(key), "очікується ключ #{key}"
    end
    assert_match %r{\Ahttps?://}, config.dig('web_scraping', 'start_page')
    assert_equal 'sqlite', config.dig('database_config', 'database_type') unless ENV['DATABASE_TYPE']
  end

  def test_config_accepts_block
    seen = nil
    AppConfigLoader.config(File.join(PROJECT_ROOT, 'config', 'default_config.yaml')) { |data| seen = data }
    assert_kind_of Hash, seen
    assert seen.key?('logging')
  ensure
    TestEnv.instance_variable_set(:@project_config, nil)
  end

  def test_pretty_print_outputs_json
    out, = capture_io { AppConfigLoader.pretty_print_config_data }
    assert JSON.parse(out).key?('default')
  end

  def test_logger_writes_info_and_errors_to_files
    log_cfg = TestEnv.project_config['logging']
    log_dir = File.join(TMP_ROOT, 'logs_root', log_cfg['directory'])
    LoggerManager.log_processed_file('stage2: інформаційне повідомлення')
    LoggerManager.log_error('stage2: повідомлення про помилку')

    app_log = File.read(File.join(log_dir, log_cfg.dig('files', 'application_log')), encoding: 'UTF-8')
    err_log = File.read(File.join(log_dir, log_cfg.dig('files', 'error_log')), encoding: 'UTF-8')
    assert_includes app_log, 'stage2: інформаційне повідомлення'
    assert_includes err_log, 'stage2: повідомлення про помилку'
    refute_includes err_log, 'stage2: інформаційне повідомлення'
  end
end
