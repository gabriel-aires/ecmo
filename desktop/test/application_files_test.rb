# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require_relative '../packaging/application_files'

class ApplicationFilesTest < Minitest::Test
  def test_only_tracked_application_files_enter_the_package
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        fixture
        Dir.chdir('desktop') do
          File.write('recipes/.env', 'local')
          File.write('ui/notes.txt', 'local')
          Stage::ApplicationFiles.copy('stage')
          expected = %w[LICENSE engine/git.rb libui.gemfile.lock recipes/default.rb start.rb ui/view.rb]
          files = Dir.glob('**/*', File::FNM_DOTMATCH, base: 'stage')
          assert_equal expected, files.select { |name| File.file?(File.join('stage', name)) }.sort
          File.write('ui/view.rb', 'uncommitted edits')
          assert_raises(RuntimeError) { Stage::ApplicationFiles.copy('second') }
          refute Dir.exist?('second')
          system('git', 'add', 'ui/view.rb', exception: true)
          assert_raises(RuntimeError) { Stage::ApplicationFiles.copy('third') }
        end
      end
    end
  end

  private

  def fixture
    system('git', 'init', '--quiet', '--template=', exception: true)
    File.write('LICENSE', 'fixture')
    File.write('.gitignore', ".env\n")
    %w[engine/git.rb recipes/default.rb start.rb ui/view.rb packaging/libui.gemfile.lock].each do |name|
      path = File.join('desktop', name)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, '# fixture')
    end
    system('git', 'add', '.', exception: true)
    system('git', '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '--no-gpg-sign', '-qm', 'test',
           exception: true)
  end
end
