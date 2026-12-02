# Точка входу додатку: збір інформації про техніку (смартфони, планшети, ноутбуки)
# з інтернет-ресурсу з використанням багатопоточності та збереженням у БД.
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

begin
  # 1. Автоматичне підключення системних та власних бібліотек
  MyApplicationDariy::AppConfigLoader.load_libs

  # 2. Завантаження конфігурації з YAML
  config = MyApplicationDariy::AppConfigLoader.config(
    File.join(APP_ROOT_DIR, 'config', 'default_config.yaml'),
    File.join(APP_ROOT_DIR, 'config', 'yaml_config')
  )
  # Перевірка завантаження конфігурації (вивід у JSON)
  MyApplicationDariy::AppConfigLoader.pretty_print_config_data

  # Логування на основі параметрів з logging.yaml
  MyApplicationDariy::LoggerManager.init_logger(config['logging'], config.dig('default', 'root_dir'))
  MyApplicationDariy::LoggerManager.log_processed_file('Конфігурацію завантажено, бібліотеки підключено')

  # 3. Налаштування параметрів запуску через Configurator
  configurator = MyApplicationDariy::Configurator.new
  configurator.configure(config.fetch('run_config', {}))
  puts "Параметри запуску: #{configurator.config}"

  # 4. Запуск додатку
  MyApplicationDariy::Engine.run(configurator.config, config)
  puts 'Готово.'
rescue Errno::ENOENT, Psych::SyntaxError => e
  warn "Помилка завантаження конфігурації: #{e.message}"
  exit 1
rescue LoadError => e
  warn "Не вдалося підключити бібліотеку: #{e.message}. Виконайте `bundle install`."
  exit 1
rescue StandardError => e
  warn "Помилка роботи додатку: #{e.class}: #{e.message}"
  warn e.backtrace.first(5).join("\n")
  exit 1
end
