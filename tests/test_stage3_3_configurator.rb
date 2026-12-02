require_relative 'test_helper'

# Етап 3.3: Configurator
class TestStage33Configurator < Minitest::Test
  include MyApplicationDariy

  REQUIRED_KEYS = %i[run_website_parser run_save_to_csv run_save_to_json
                     run_save_to_yaml run_save_to_sqlite run_save_to_mongodb].freeze

  def test_defaults_are_zero
    config = Configurator.new.config
    REQUIRED_KEYS.each { |key| assert_equal 0, config[key], key.to_s }
  end

  def test_configure_updates_existing_keys
    configurator = Configurator.new
    configurator.configure(run_website_parser: 1, run_save_to_csv: 1, run_save_to_yaml: 1, run_save_to_sqlite: 1)
    assert_equal 1, configurator.config[:run_website_parser]
    assert_equal 1, configurator.config[:run_save_to_sqlite]
    assert_equal 0, configurator.config[:run_save_to_json]
  end

  def test_configure_warns_about_unknown_keys
    configurator = Configurator.new
    _, err = capture_io { configurator.configure(bad_key: 1) }
    assert_includes err, 'bad_key'
    refute configurator.config.key?(:bad_key)
  end

  def test_configure_accepts_string_keys_from_yaml
    configurator = Configurator.new
    configurator.configure(TestEnv.project_config['run_config'])
    assert_equal 1, configurator.config[:run_website_parser]
  end

  def test_available_methods
    assert_equal REQUIRED_KEYS.sort, Configurator.available_methods.sort
  end

  def test_instances_do_not_share_state
    a = Configurator.new
    a.configure(run_save_to_csv: 1)
    assert_equal 0, Configurator.new.config[:run_save_to_csv]
  end
end
