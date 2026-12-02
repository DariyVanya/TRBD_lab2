source 'https://rubygems.org'

ruby '>= 3.1'

gem 'csv'
gem 'faker'
gem 'mechanize'
gem 'nokogiri'
gem 'pony'
gem 'rake'
gem 'rubyzip', '>= 3.0'
gem 'sidekiq', '~> 7.3'
gem 'sqlite3'

# Драйвер MongoDB (на Windows потребує DevKit/MSYS2 для збірки bson; у Docker ставиться сам)
group :mongodb, optional: true do
  gem 'mongo'
end

group :test do
  gem 'minitest', '~> 5.25' # у 6.x minitest/mock винесено в окремий гем
  gem 'webrick' # локальний сайт-фікстура для тестів парсера
end
