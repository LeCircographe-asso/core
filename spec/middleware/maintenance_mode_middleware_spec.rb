# frozen_string_literal: true

require 'rails_helper'

RSpec.describe MaintenanceModeMiddleware do
  let(:app) do
    lambda do |_env|
      [ 200, { 'Content-Type' => 'text/plain' }, [ 'OK' ] ]
    end
  end

  subject(:middleware) { described_class.new(app) }

  let(:flag_path) { Rails.root.join('tmp/maintenance.flag') }

  around do |example|
    original_env = ENV.fetch('MAINTENANCE_MODE', nil)
    FileUtils.rm_f(flag_path)

    example.run
  ensure
    if original_env.nil?
      ENV.delete('MAINTENANCE_MODE')
    else
      ENV['MAINTENANCE_MODE'] = original_env
    end
    FileUtils.rm_f(flag_path)
  end

  def call_with(path, method: 'GET')
    env = Rack::MockRequest.env_for(path, method: method)
    middleware.call(env)
  end

  context 'when MAINTENANCE_MODE env is true' do
    before { ENV['MAINTENANCE_MODE'] = 'true' }

    it 'returns 503 for standard requests' do
      status, _headers, _body = call_with('/')
      expect(status).to eq(503)
    end

    it 'tells crawlers to come back later, without a noindex' do
      _status, headers, _body = call_with('/')
      expect(headers['Retry-After']).to eq('300')
      expect(headers).not_to have_key('X-Robots-Tag')
    end

    it 'counts the visit apart in Umami when the environment has a website' do
      allow(Umami).to receive_messages(tracked_website_id: 'site-id', domain: 'lecircographe.fr')

      html = call_with('/activation/secret-token/edit').last.first
      script = Nokogiri::HTML(html).at_css('script')
      expect(html).to include('url: "/maintenance"')
      expect(html).not_to include('secret-token')
      expect(script['data-auto-track']).to eq('false')
      expect(script['src']).to eq('https://analytics.lecircographe.fr/script.js')
      expect(script['data-website-id']).to eq('site-id')
      expect(script['data-domains']).to eq('lecircographe.fr')
      expect(script['data-tag']).to eq('maintenance')
    end

    it 'still shows the page without tracking when Umami is not configured or fails' do
      expect(call_with('/').last.first).not_to include('umami', 'script.js')

      allow(Umami).to receive(:tracked_website_id).and_raise(StandardError)
      status, _headers, body = call_with('/')
      expect(status).to eq(503)
      expect(body.first).to include('Nous revenons très vite')
      expect(body.first).not_to include('umami', 'script.js')
    end

    it 'offers the installation: manifest linked, service worker registered' do
      body = middleware.call(Rack::MockRequest.env_for('/')).last.join

      expect(body).to include('<link rel="manifest" href="/manifest.json" />', 'navigator.serviceWorker.register("/service-worker"')
    end

    it 'allows manifest requests' do
      status, _headers, _body = call_with('/manifest')
      expect(status).to eq(200)
    end

    it 'allows service worker requests' do
      status, _headers, _body = call_with('/service-worker.js')
      expect(status).to eq(200)
    end

    it 'allows HEAD requests for manifest' do
      status, _headers, _body = call_with('/manifest.json', method: 'HEAD')
      expect(status).to eq(200)
    end

    it 'allows fingerprinted asset requests' do
      status, _headers, _body = call_with('/assets/application-abc123.css')
      expect(status).to eq(200)
    end

    it 'allows the favicon icons' do
      expect(call_with('/icon.png').first).to eq(200)
      expect(call_with('/email-logo.png').first).to eq(200)
      expect(call_with('/icon.svg').first).to eq(200)
    end

    it 'allows robots.txt so crawlers always get a clean response' do
      status, _headers, _body = call_with('/robots.txt')
      expect(status).to eq(200)
    end
  end

  context 'when the landing page is on during maintenance' do
    around do |example|
      original = ENV.fetch('MAINTENANCE_LANDING_PAGE', nil)
      ENV['MAINTENANCE_MODE'] = 'true'
      ENV['MAINTENANCE_LANDING_PAGE'] = 'true'
      example.run
    ensure
      original.nil? ? ENV.delete('MAINTENANCE_LANDING_PAGE') : ENV['MAINTENANCE_LANDING_PAGE'] = original
    end

    it 'answers the home page with an indexable presentation of the association' do
      status, headers, body = call_with('/')
      html = Nokogiri::HTML(body.join)

      expect(status).to eq(200)
      expect(headers.keys).not_to include('X-Robots-Tag', 'Retry-After')
      expect(html.at_css('title').text).to include('Le Circographe', 'Toulouse')
      expect(html.at_css('meta[name=description]')['content']).to include('cirque')
      expect(html.at_css('link[rel=canonical]')['href']).to eq('https://lecircographe.fr/')
      expect(html.at_css('meta[name=robots]')).to be_nil
      expect(html.text).to include('97 bis boulevard de Suisse')
      expect(html.text).not_to include('maintenance en cours', 'Maintenance en cours')
    end

    it 'keeps every other address closed' do
      %w[/association /sitemap.xml /admin].each { |path| expect(call_with(path).first).to eq(503), path }
      expect(call_with('/', method: 'POST').first).to eq(503)
    end

    it 'closes the home page too when the flag file is set' do
      FileUtils.mkdir_p(flag_path.dirname)
      File.write(flag_path, "true\n")
      expect(call_with('/').first).to eq(503)
    end

    it 'has no effect once maintenance is off' do
      ENV['MAINTENANCE_MODE'] = 'false'
      expect(call_with('/').last).to eq([ 'OK' ])
    end
  end

  context 'when the maintenance flag file exists' do
    before do
      FileUtils.mkdir_p(flag_path.dirname)
      File.write(flag_path, "true\n")
    end

    it 'returns 503 for standard requests' do
      status, _headers, _body = call_with('/')
      expect(status).to eq(503)
    end

    it 'treats empty file content as true' do
      File.write(flag_path, '')
      status, _headers, _body = call_with('/')
      expect(status).to eq(503)
    end
  end

  context 'when maintenance is disabled' do
    before { ENV['MAINTENANCE_MODE'] = 'false' }

    it 'passes through to the app' do
      status, _headers, _body = call_with('/')
      expect(status).to eq(200)
    end
  end
end
