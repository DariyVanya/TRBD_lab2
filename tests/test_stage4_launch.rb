require_relative 'test_helper'
require 'open3'

# Етап 4: точка входу main.rb, Rake-задачі, ArchiveSender
class TestStage4Launch < Minitest::Test
  include MyApplicationDariy

  def ruby_in_project(*args)
    Dir.chdir(PROJECT_ROOT) { Open3.capture2e(Gem.ruby, *args) }
  end

  def test_entry_points_have_valid_syntax
    %w[main.rb sidekiq_boot.rb Rakefile].each do |file|
      output, status = ruby_in_project('-c', file)
      assert status.success?, "#{file}: #{output}"
    end
  end

  def test_main_uses_loader_configurator_and_engine
    source = File.read(File.join(PROJECT_ROOT, 'main.rb'), encoding: 'UTF-8')
    assert_includes source, 'AppConfigLoader.load_libs'
    assert_includes source, 'AppConfigLoader.config'
    assert_includes source, 'Configurator.new'
    assert_includes source, 'Engine.run'
    assert_match(/rescue .*=> e/, source, 'main.rb має обробляти виключення')
  end

  def test_rake_tasks_are_defined
    require 'rake'
    app = Rake::Application.new
    Rake.with_application(app) { load File.join(PROJECT_ROOT, 'Rakefile') }
    %w[run test worker default].each { |task| assert app.lookup(task), "немає rake-задачі #{task}" }
  end

  def test_archive_sender_is_sidekiq_job
    assert_includes ArchiveSender.ancestors, Sidekiq::Job
    assert_equal 'archives', ArchiveSender.get_sidekiq_options['queue']
  end

  def test_archive_sender_delivers_mail_with_attachment
    archive = File.join(TestEnv.fresh_dir('mail'), 'results.zip')
    File.binwrite(archive, 'zip-bytes')
    sent = nil
    Pony.stub(:mail, ->(opts) { sent = opts }) do
      ArchiveSender.new.perform(archive, 'to' => 'teacher@example.com', 'from' => 'lab@example.com',
                                         'smtp' => { 'address' => 'localhost', 'port' => 25 })
    end
    assert_equal 'teacher@example.com', sent[:to]
    assert_equal 'zip-bytes', sent[:attachments]['results.zip']
    assert_equal :smtp, sent[:via]
    refute sent[:via_options].key?(:authentication), 'без user_name - SMTP без авторизації'
  end
end
