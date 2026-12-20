# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require_relative '../packaging/signature'

class SignatureTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @key = File.join(@dir, 'test only')
    @signers = File.join(@dir, 'allowed_signers')
    @archive = File.join(@dir, 'ecmo-libui-linux-x86_64.tar.gz')
    File.binwrite(@archive, "example\x00binary\n")
    system('ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', @key, exception: true)
    File.write(@signers, "ecmo-desktop #{File.read("#{@key}.pub")}")
    @signature = Distribution::Signature.new('0.1.0', @archive)
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def test_release_commands_and_invalid_inputs
    output, = capture_io do
      Distribution::Signature.run(['sign', '0.1.0', @archive, @key])
      Distribution::Signature.run(['verify', '0.1.0', @archive, @signers])
    end
    assert_includes output, 'verify succeeded'
    capture_io do
      assert_raises(SystemExit) { Distribution::Signature.run([]) }
      assert_raises(SystemExit) { Distribution::Signature.run(['bogus', '0.1.0', @archive, @key]) }
    end
  end

  def test_only_the_intended_version_file_and_publisher_verify
    assert_raises(ArgumentError) { @signature.verify(@signers) }
    @signature.sign(@key)
    assert @signature.verify(@signers)
    assert_raises(Errno::EEXIST) { @signature.sign(@key) }
    wrong = Distribution::Signature.new('0.2.0', @archive)
    assert_raises(ArgumentError) { wrong.verify(@signers) }
    renamed = File.join(@dir, 'ecmo-desktop.rb')
    FileUtils.cp(@archive, renamed)
    FileUtils.cp("#{@archive}.sig", "#{renamed}.sig")
    assert_raises(ArgumentError) { Distribution::Signature.new('0.1.0', renamed).verify(@signers) }
    File.write(@signers, "other #{File.read("#{@key}.pub")}")
    assert_raises(ArgumentError) { @signature.verify(@signers) }
    other = File.join(@dir, 'untrusted')
    system('ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', other, exception: true)
    File.write(@signers, "ecmo-desktop #{File.read("#{other}.pub")}")
    assert_raises(ArgumentError) { @signature.verify(@signers) }
  end

  def test_refuses_modified_files_and_links
    @signature.sign(@key)
    File.binwrite(@archive, 'changed')
    assert_raises(ArgumentError) { @signature.verify(@signers) }
    File.unlink(@archive)
    File.symlink(@signers, @archive)
    assert_raises(ArgumentError) { @signature.sign(@key) }
    assert_raises(ArgumentError) { Distribution::Signature.new('latest', @archive) }
    assert_raises(ArgumentError) { Distribution::Signature.new('1.0.0', @signers) }
  end
end
