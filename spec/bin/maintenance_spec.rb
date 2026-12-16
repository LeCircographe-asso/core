# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

# Runs the real script with fake ssh, docker and curl commands: no server is contacted.
RSpec.describe "bin/maintenance" do
  let(:script) { File.expand_path("../../bin/maintenance", __dir__) }
  let(:sandbox) { Dir.mktmpdir }
  let(:flag) { File.join(sandbox, "maintenance") }

  before do
    fake("ssh", 'shift; exec "$@"')
    fake("docker", <<~'SH')
      echo "$*" >> "$SANDBOX/docker.log"
      if [ "$1" = ps ]; then echo "$FAKE_CONTAINERS"; exit; fi
      shift 2
      cd "$SANDBOX"
      if [ "$1" = sh ]; then
        exec sh -c "$(printf '%s' "$3" | sed "s#/tmp/maintenance#$SANDBOX/maintenance#g")"
      fi
      rm -f "$SANDBOX/maintenance"
    SH
    fake("curl", <<~'SH')
      if [ -f "$SANDBOX/maintenance" ] || [ "${MAINTENANCE_MODE:-}" = true ]; then printf 503; else printf 200; fi
    SH
  end

  after { FileUtils.remove_entry(sandbox) }

  def fake(name, body)
    path = File.join(sandbox, name)
    File.write(path, "#!/bin/sh\n#{body}\n")
    File.chmod(0o755, path)
  end

  def run(*args, mode: nil, containers: "abc123")
    env = { "PATH" => "#{sandbox}:#{ENV.fetch('PATH')}", "SANDBOX" => sandbox,
            "MAINTENANCE_MODE" => mode, "FAKE_CONTAINERS" => containers }
    Open3.capture3(env, script, *args)
  end

  it "closes the site, then reopens it" do
    out, _err, status = run("enable", "production")
    expect(status).to be_success
    expect(File.read(flag)).to eq("true\n")
    expect(out).to include("closed", "Flag file:        on")

    out, _err, status = run("disable", "production")
    expect(status).to be_success
    expect(File).not_to exist(flag)
    expect(out).to include("open", "Flag file:        off")
  end

  it "only touches the containers of the requested environment" do
    run("enable", "staging")

    log = File.read(File.join(sandbox, "docker.log"))
    expect(log).to include("label=service=circographe-staging")
    expect(log).not_to include("production")
  end

  it "changes nothing when asked for the status" do
    out, _err, status = run("status", "production")

    expect(status).to be_success
    expect(File).not_to exist(flag)
    expect(out).to include("open", "not set")
  end

  it "explains why the site stays closed when MAINTENANCE_MODE is true" do
    _out, err, status = run("disable", "production", mode: "true")

    expect(status).not_to be_success
    expect(err).to include("config/deploy.production.yml")
  end

  it "does not mistake the shell's MAINTENANCE_MODE for the local server's" do
    fake("curl", "printf 503")
    out, err, status = run("disable", "local")

    expect(status).not_to be_success
    expect(out).to include("unknown (set in the server process)")
    expect(err).to include("restart bin/dev")
  end

  it "fails when no container is running" do
    _out, err, status = run("enable", "production", containers: "")

    expect(status).not_to be_success
    expect(err).to include("No running circographe-production container")
  end

  it "refuses a missing or unknown environment" do
    [ %w[enable], %w[enable prod], %w[stop production] ].each do |args|
      _out, err, status = run(*args)
      expect(status.exitstatus).to eq(2)
      expect(err).to include("Usage")
    end
  end
end
