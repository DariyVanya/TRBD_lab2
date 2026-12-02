# Спільне оточення для тестів (Minitest).
# Тести працюють ізольовано: усі файли пишуться у tests/tmp, сайт підміняється локальним
# HTTP-сервером з tests/fixtures/site, тому інтернет для тестів не потрібен.
require 'minitest/autorun'
require 'minitest/mock'
require 'fileutils'
require 'webrick'
require 'stringio'

TESTS_DIR = File.expand_path(__dir__)
PROJECT_ROOT = File.expand_path('..', TESTS_DIR)
TMP_ROOT = File.join(TESTS_DIR, 'tmp')

require File.join(PROJECT_ROOT, 'libs', 'app_config_loader')
MyApplicationDariy::AppConfigLoader.load_libs

module TestEnv
  module_function

  # Справжня конфігурація проєкту (як її бачить main.rb)
  def project_config
    @project_config ||= MyApplicationDariy::AppConfigLoader.config(
      File.join(PROJECT_ROOT, 'config', 'default_config.yaml'),
      File.join(PROJECT_ROOT, 'config', 'yaml_config')
    )
  end

  # Копія конфігурації, де root_dir - окрема тимчасова папка тесту
  def config_in(dir)
    cfg = Marshal.load(Marshal.dump(project_config))
    cfg['default']['root_dir'] = dir
    cfg
  end

  def fresh_dir(name)
    dir = File.join(TMP_ROOT, name)
    FileUtils.rm_rf(dir)
    FileUtils.mkdir_p(dir)
    dir
  end

  def init_test_logger
    return if @logger_ready

    MyApplicationDariy::LoggerManager.init_logger(project_config['logging'], fresh_dir('logs_root'))
    @logger_ready = true
  end

  # Локальний "інтернет-магазин" з фікстур, піднімається один раз на всі тести
  def fixture_site_url
    @fixture_site_url ||= begin
      server = WEBrick::HTTPServer.new(
        Port: 0, BindAddress: '127.0.0.1',
        DocumentRoot: File.join(TESTS_DIR, 'fixtures', 'site'),
        Logger: WEBrick::Log.new(StringIO.new), AccessLog: []
      )
      Thread.new { server.start }
      Minitest.after_run { server.shutdown }
      "http://127.0.0.1:#{server.config[:Port]}"
    end
  end

  # Конфігурація парсера, націлена на локальний сайт (селектори - з реального web_parser.yaml)
  def parser_config_in(dir)
    cfg = config_in(dir)
    cfg['web_scraping'].merge!(
      'start_page' => "#{fixture_site_url}/",
      'categories' => [
        { 'name' => 'Смартфони', 'path' => '/phones.html' },
        { 'name' => 'Планшети', 'path' => '/tablets.html' }
      ],
      'threads_count' => 3,
      'request_timeout' => 5
    )
    cfg
  end
end

TestEnv.init_test_logger
Minitest.after_run do
  MyApplicationDariy::LoggerManager.close
  FileUtils.rm_rf(TMP_ROOT) unless ENV['KEEP_TMP']
end
