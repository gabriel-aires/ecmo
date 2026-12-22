# frozen_string_literal: true

require 'socket'
require 'timeout'

# Only the local QEMU console receives answers. The guest has no host mount.
answers = <<~INSTALL
  System hostname = ecmo
  Network interface to configure = vio0
  IPv4 address for vio0 = autoconf
  IPv6 address for vio0 = none
  Network interface to configure = done
  Default IPv4 route = none
  DNS nameservers = none
  Password for root = *************
  Setup a user = deploy
  Password for user = *************
  Public ssh key for user deploy = #{File.read('client.pub').strip}
  Allow root ssh login = no
  What timezone = UTC
  Which disk is the root disk = sd0
  Use (W)hole disk = whole
  Location of sets = cd0
  Set name(s) = done
  Continue without verification = yes
  Location of sets = done
INSTALL

def send_lines(console, lines)
  lines.each do |line|
    console.write("#{line}\r")
    sleep 0.25
  end
end

def await_prompt(marker)
  puts "Waiting for OpenBSD console marker #{marker}"
  $stdout.flush
  Timeout.timeout(900) do
    File.open('console.log', 'rb') do |log|
      buffer = +''
      until buffer.include?(marker)
        chunk = log.read(8192)
        sleep 1 unless chunk
        buffer = buffer[-256..] || buffer
        buffer << chunk if chunk
        abort 'Invalid OpenBSD install response' if buffer.include?('Question has no answer')
      end
    end
  end
end

await_prompt('(S)hell?')
UNIXSocket.open('console.sock') do |console|
  # The upstream ISO omits SHA256.sig for its embedded sets. The caller
  # verifies the entire ISO against a pinned digest before extracting them.
  lines = ['s', "cat >/tmp/answers <<'EOF'", *answers.lines(chomp: true), 'EOF', '/install -af /tmp/answers']
  send_lines(console, lines)
  sleep 1
end
await_prompt('CONGRATULATIONS!')
UNIXSocket.open('console.sock') do |console|
  send_lines(console, [
               'test -f /tmp/ai/ai.done || exit',
               "echo 'set tty com0' >/mnt/etc/boot.conf",
               "echo 'cat /etc/ssh/ssh_host_ed25519_key.pub >/dev/console' >>/mnt/etc/rc.local",
               'reboot'
             ])
  sleep 1
end
