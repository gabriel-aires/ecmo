# frozen_string_literal: true

require_relative 'stage'

# Build under RubyInstaller x64 UCRT. The distribution includes the DLLs
# beside Ruby, never the development kit or the user's installed gems.
module WindowsPackage
  extend Stage

  module_function

  def build
    abort 'Use RubyInstaller x64 UCRT 4.0.9' unless RUBY_PLATFORM == 'x64-mingw-ucrt' && RUBY_VERSION == '4.0.9'

    dir = 'build/ecmo-desktop'
    mkdir_p %w[build dist]
    mkdir dir
    stage_application(dir)
    runtime = stage_ruby(dir)
    stage_installer(runtime)
    stage_extension_libraries(runtime)
    compile_launcher(dir)
  end

  def stage_installer(runtime)
    bin = File.dirname(RbConfig.ruby)
    # RubyInstaller resolves core libraries through the adjacent assembly manifest.
    cp_r "#{bin}/ruby_builtin_dlls", "#{runtime}/bin"
    cp Dir.glob('*.dll', base: bin).map { |name| File.join(bin, name) }, "#{runtime}/bin"
    cp "#{bin}/rubyw.exe", "#{runtime}/bin"
    # RubyGems' Windows defaults require the runtime helpers in site_ruby.
    lib = RbConfig::CONFIG.fetch('rubylibprefix')
    version = RbConfig::CONFIG.fetch('ruby_version')
    cp_r "#{lib}/site_ruby/#{version}/ruby_installer", "#{runtime}/lib/ruby/#{version}"
  end

  # Native gems are compiled against the UCRT toolchain. Use the libraries
  # that loaded successfully in this process, including transitive imports.
  def stage_extension_libraries(runtime)
    require_relative 'native_check'
    powershell = 'C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe'
    script = File.expand_path('windows_libraries.ps1', __dir__)
    system powershell, '-NoProfile', '-NonInteractive', '-File', script, Process.pid.to_s,
           File.expand_path("#{runtime}/bin"), File.dirname(RbConfig.ruby), exception: true
  end

  def compile_launcher(dir)
    compiler = 'C:/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe'
    output = File.join(dir, 'ecmo-desktop.exe').tr('/', '\\')
    system compiler, '/nologo', '/target:winexe', '/platform:x64', '/optimize+',
           "/out:#{output}", 'packaging\\Launcher.cs', exception: true
  end
end

WindowsPackage.build
