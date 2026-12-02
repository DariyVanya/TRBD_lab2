# Запуск усіх тестів:           ruby tests/run_all.rb
# Лише тести одного етапу:      ruby tests/run_all.rb stage3_4
# (запускати з кореня проєкту; те саме робить `rake test`)

# Ruby на Windows визначає шлях головного скрипта в кодуванні консолі (cp866),
# через що кириличні каталоги (напр. "ТРБД") ламаються. Відновлюємо коректний шлях.
TESTS_ROOT_DIR = lambda do |dir, relative|
  return dir if dir.valid_encoding? && File.directory?(dir)

  [Encoding.find('locale'), 'IBM866', 'Windows-1251'].each do |enc|
    candidate = dir.dup.force_encoding(enc).encode('UTF-8')
    return candidate if File.directory?(candidate)
  rescue EncodingError
    next
  end
  File.expand_path(relative, Dir.pwd)
end.call(File.expand_path(__dir__), File.dirname(__FILE__))

filter = ARGV.reject { |arg| arg.start_with?('-') }
ARGV.replace(ARGV - filter) # решту опцій (напр. -v) отримає Minitest

files = Dir.glob(File.join(TESTS_ROOT_DIR, 'test_*.rb')).sort
files.select! { |f| filter.any? { |pattern| File.basename(f).include?(pattern) } } unless filter.empty?
abort "Не знайдено тестів за фільтром: #{filter.join(', ')}" if files.empty?

files.each { |file| require file }
