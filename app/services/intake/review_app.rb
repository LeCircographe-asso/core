# frozen_string_literal: true

module Intake
  # The page where a person compares each scan with what was read (bin/rails intake:review). A small server of its
  # own, for this computer only: it is not a page of the website, and is not mounted in its routes.
  class ReviewApp
    PORT = 4747
    HOSTS = [ "localhost:#{PORT}", "127.0.0.1:#{PORT}" ].freeze
    FILTERS = %w[todo ready aside known].freeze
    GROUPS = {
      identity: %w[membership_number last_name first_name birth_date],
      membership: %w[form_date payment_amount payment_method reduced_rate_reason],
      contact: %w[email phone address postal_code city],
      about: %w[occupation specialty image_rights newsletter get_involved emergency_contact_name emergency_contact_phone],
      pass: %w[pass_product tickets_used]
    }.freeze
    ANSWERS = %w[oui non].freeze
    OPTIONS = {
      "payment_amount" => %w[7 10], "payment_method" => Form::PAYMENT_METHODS.values, "reduced_rate_reason" => PrintedForm::REASONS.keys,
      "occupation" => PrintedForm::CHOICES["occupation"].keys,
      "image_rights" => ANSWERS, "newsletter" => ANSWERS, "get_involved" => ANSWERS
    }.freeze
    # Anything else can be typed in these.
    FREE = %w[payment_amount occupation].freeze

    def initialize(sheet:, scans:, export_path:, members: MembersFile.new, addresses: nil, people: nil)
      @sheet = sheet
      @pages = scans.pages.index_by(&:name)
      @export_path = export_path
      @members = members
      @addresses = addresses
      @people = people
      @token = SecureRandom.hex(16)
      update
    end

    def call(env)
      request = Rack::Request.new(env)
      # Another website open in the browser must not reach these pages, even by pointing its own name here.
      return answer(403, "") unless request.host_with_port.in?(HOSTS)
      return answer(403, "") if request.post? && !ActiveSupport::SecurityUtils.secure_compare(request.params["token"].to_s, token)

      case [ request.request_method, request.path_info ]
      when %w[GET /] then show(request.params)
      when %w[GET /scan] then scan(request.params["name"])
      when %w[POST /save] then save(request.params)
      when %w[POST /add] then add(request.params)
      when %w[POST /export] then export
      else answer(404, "")
      end
    end

    private

    attr_reader :sheet, :pages, :export_path, :members, :addresses, :people, :token

    def show(params, notice: nil)
      forms = sheet.forms
      forms = update if forms.any? { |form| form["status"].nil? }
      filter = params["filter"].presence_in(FILTERS) || "todo"
      listed = forms.select { |form| form.state == filter }
      form = params["name"] ? forms.find { |candidate| candidate["source_file"] == params["name"] } : listed.first
      assigns = { form:, suggestions: suggestions(form, forms), listed:, filter:, token:, counts: forms.map(&:state).tally, missing: @missing,
                  notice: notice || (I18n.t("intake.review.still_refused") if params["refused"]) }
      answer(200, ActionController::Base.renderer.render(template: "intake/review", layout: false, assigns:), "text/html; charset=utf-8")
    end

    def scan(name)
      page = pages[name.to_s.sub(Form::EXTRA, "")]
      return answer(404, "") unless page

      answer(200, page.read, page.number || name.downcase.end_with?(".png") ? "image/png" : "image/jpeg")
    rescue Scans::Error
      answer(404, "")
    end

    def save(params)
      name = params["name"]
      before = sheet.forms.select { |form| form.state == "todo" }.pluck("source_file")
      forms = update do |current|
        form = current.find { |candidate| candidate["source_file"] == name }
        return answer(404, "") unless form

        correct(form, current, params)
      end
      return redirect(name:, refused: 1) if params["decision"] != "aside" && forms.find { |form| form["source_file"] == name }.state == "todo"

      redirect(name: following(name, before, forms))
    end

    # Several people on one sheet: keeps what was typed on this form, without saying it was read again, and opens an
    # empty one on the same scan, placed after the others of this page.
    def add(params)
      added = nil
      update do |current|
        form = current.find { |candidate| candidate["source_file"] == params["name"] }
        return answer(404, "") unless form

        reviewed = form["reviewed"]
        correct(form, current, params)
        form["reviewed"] = reviewed
        names = current.pluck("source_file")
        added = (2..).lazy.map { |count| "#{form.page_name} ##{count}" }.find { |name| names.exclude?(name) }
        current.insert(current.rindex { |candidate| candidate.page_name == form.page_name } + 1, Form.new("source_file" => added))
      end
      redirect(name: added)
    end

    # { name of the proposal => { text:, values: { field => value } } }, until someone has read the form again.
    def suggestions(form, forms)
      return {} if form.nil? || form.reviewed?

      { "person" => known_person(form), "membership_number" => number_by_place(form, forms), "address" => official_address(form), "email" => right_email(form) }.compact
    end

    def known_person(form)
      values = people&.corrections(form)
      { text: values.map { |field, value| "#{I18n.t("intake.fields.#{field}")} : #{value}" }.join(", "), values: } if values.present?
    end

    def number_by_place(form, forms)
      place = form.number_by_place
      return if place.nil? || place == form.number
      return if form.number && forms.one? { |other| other.number == form.number && !other.set_aside? } && form.numbers_in_file.cover?(form.parsed_number[:number])

      { text: place, values: { "membership_number" => place } }
    end

    def official_address(form)
      official = addresses&.suggestion(form)
      { text: official.to_s, values: { "address" => official.address, "postal_code" => official.postal_code, "city" => official.city } } if official
    end

    def right_email(form)
      email = Contact.email_suggestion(form["email"], known: members.email_domains)
      { text: email, values: { "email" => email } } if email
    end

    # A proposal is taken only if its box was ticked, and never over a field changed by hand as well. An address goes
    # with its postal code and town: all or nothing.
    def accept(form, forms, params)
      suggestions(form, forms).each do |name, proposal|
        next unless params["accept_#{name}"]

        untouched = proposal[:values].select { |field, _value| params.fetch(field, form[field]).to_s.squish == form[field].to_s }
        params.merge!(untouched) if name == "person" || untouched.size == proposal[:values].size
      end
    end

    def correct(form, forms, params)
      accept(form, forms, params)
      GROUPS.values.flatten.each { |field| form[field] = params[field].to_s.squish if params.key?(field) }
      form["reviewed"] = params["decision"] == "aside" ? Form::ASIDE : "1"
    end

    # The next one to read again after this one, else the first of those passed over.
    def following(name, before, forms)
      todo = forms.select { |form| form.state == "todo" }.pluck("source_file")
      later = before.drop_while { |candidate| candidate != name }.drop(1)
      (later & todo).first || todo.first
    end

    def export
      written = Exporter.new(update, path: export_path, members:).call
      show({}, notice: I18n.t("intake.review.exported", count: written.size, path: export_path))
    end

    # Every change is checked against all the other forms at once.
    def update
      # Outside the lock: the address service may be slow.
      addresses&.prepare(sheet.forms)
      sheet.update do |forms|
        yield forms if block_given?
        @missing = Checker.new(forms, members:, addresses:, people:).call.missing_numbers
      end
    end

    def redirect(**query) = [ 303, { "location" => "/?#{query.compact.to_query}" }, [] ]

    def answer(status, body, type = "text/plain")
      [ status, { "content-type" => type, "cache-control" => "no-store", "referrer-policy" => "no-referrer" }, [ body ] ]
    end
  end
end
