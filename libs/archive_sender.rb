require 'sidekiq'
require 'pony'

module MyApplicationDariy
  # Фонова задача Sidekiq: відправка ZIP-архіву з результатами поштою через Pony.
  # Постановка в чергу: ArchiveSender.perform_async(archive_path, settings)
  # Виконання: окремий процес `sidekiq -r ./sidekiq_boot.rb` (потрібен Redis).
  class ArchiveSender
    include Sidekiq::Job
    sidekiq_options queue: 'archives', retry: 3

    def perform(archive_path, settings)
      raise ArgumentError, "Архів не знайдено: #{archive_path}" unless File.exist?(archive_path)

      smtp = (settings['smtp'] || {}).transform_keys(&:to_sym)
      if smtp[:user_name].to_s.empty?
        smtp.delete(:user_name)
        smtp.delete(:authentication) # SMTP без авторизації
      else
        smtp[:password] ||= ENV['SMTP_PASSWORD']
        smtp[:authentication] = smtp[:authentication]&.to_sym
      end

      Pony.mail(
        to: settings.fetch('to'),
        from: settings.fetch('from'),
        subject: settings.fetch('subject', 'Результати парсингу'),
        body: "Архів з результатами парсингу: #{File.basename(archive_path)}",
        attachments: { File.basename(archive_path) => File.binread(archive_path) },
        via: :smtp,
        via_options: smtp
      )
      LoggerManager.log_processed_file("Архів #{archive_path} відправлено на #{settings['to']}")
    rescue StandardError => e
      LoggerManager.log_error("Помилка відправки архіву #{archive_path}: #{e.message}")
      raise
    end

    # Налаштування підключення Sidekiq-клієнта до Redis
    def self.configure_redis(url)
      Sidekiq.configure_client { |c| c.redis = { url: url, timeout: 2 } }
      Sidekiq.configure_server { |c| c.redis = { url: url } }
    end
  end
end
