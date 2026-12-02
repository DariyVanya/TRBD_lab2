# Завантаження додатку для процесу Sidekiq (виконує ArchiveSender)
# Ruby на Windows визначає шлях головного скрипта в кодуванні консолі (cp866),
# через що кириличні каталоги (напр. "ТРБД") ламаються. Відновлюємо коректний шлях.
APP_ROOT_DIR = lambda do |dir, relative|
  return dir if dir.valid_encoding? && File.directory?(dir)

  [Encoding.find('locale'), 'IBM866', 'Windows-1251'].each do |enc|
    candidate = dir.dup.force_encoding(enc).encode('UTF-8')
    return candidate if File.directory?(candidate)
  rescue EncodingError
    next
  end
  # запасний варіант: відносний __FILE__ + поточний каталог (Dir.pwd повертає коректний UTF-8)
  File.expand_path(relative, Dir.pwd)
end.call(File.expand_path(__dir__), File.dirname(__FILE__))
require File.join(APP_ROOT_DIR, 'libs', 'app_config_loader')

MyApplicationDariy::AppConfigLoader.load_libs
config = MyApplicationDariy::AppConfigLoader.config(File.join(APP_ROOT_DIR, 'config', 'default_config.yaml'))
MyApplicationDariy::LoggerManager.init_logger(config['logging'], config.dig('default', 'root_dir'))
MyApplicationDariy::ArchiveSender.configure_redis(config.dig('archive_sender', 'redis_url'))
