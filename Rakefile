require 'rake'

# Скрипти запускаються з кореня проєкту з відносними шляхами: абсолютний шлях
# з кирилицею Windows передає в ruby.exe з втратами ("ТРБД" -> "????").
RUBY = Gem.ruby

desc 'Запуск додатку (main.rb)'
task :run do
  Dir.chdir(__dir__) { sh RUBY, 'main.rb' }
end

desc 'Тести по етапах лабораторної (Minitest). Фільтр: rake test ONLY=stage3_4'
task :test do
  Dir.chdir(__dir__) { sh RUBY, 'tests/run_all.rb', *ENV.fetch('ONLY', '').split(',') }
end

desc 'Запуск Sidekiq-воркера для відправки архівів (потрібен Redis)'
task :worker do
  Dir.chdir(__dir__) { sh 'sidekiq', '-r', './sidekiq_boot.rb', '-q', 'archives' }
end

task default: :run
