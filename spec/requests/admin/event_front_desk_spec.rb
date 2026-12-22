# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin event front desk", type: :request do
  let(:volunteer) { create(:user, :volunteer, person: create(:person)) }
  let(:event) { create(:event, name: "Marché de Noël", date: Time.current.change(hour: 12)) }
  let!(:basic) { create(:membership_type, :basic, price_cents: 100) }
  let(:person) { create(:person) }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }

  before { login_as(volunteer) }

  it "opens in the context of the event, with the reason for offering filled in" do
    get admin_event_front_desk_path(event)

    expect(response.body).to include("Accueil : Marché de Noël", admin_event_front_desk_checkout_path(event), admin_event_front_desk_people_path(event))
    expect(Nokogiri::HTML(response.body).at_css("#checkout_offer_reason")["value"]).to eq("Marché de Noël")
  end

  it "proposes the simple membership, already chosen, and no contribution" do
    create(:membership_type, :circus)

    get admin_event_front_desk_person_path(event, person)

    row = Nokogiri::HTML(response.body)
    expect(row.css("input[name$='[membership_type_id]']").pluck("value")).to eq([ "", basic.id.to_s ])
    expect(row.at_css("input[name$='[membership_type_id]'][checked]")["value"]).to eq(basic.id.to_s)
    expect(row.css("input[name$='[contribution_formula_id]']")).to be_empty
  end

  it "says when the running membership started after a past event" do
    event.update_columns(date: 3.days.ago, ends_at: nil) # rubocop:disable Rails/SkipsModelValidations
    create(:membership, :active, person: person, membership_type: basic, started_at: 1.day.ago.to_date, ended_at: 1.year.from_now.to_date)

    get admin_event_front_desk_person_path(event, person)

    expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.front_desk.cart_row.event.membership_after")))
  end

  it "records the visit, then links to the list of the event" do
    post admin_event_front_desk_checkout_path(event), headers: turbo_stream, params: {
      checkout: { payer_id: person.id, payment_method: "cash", items: { person.id => { person_id: person.id, membership_type_id: basic.id, check_in: "1" } } }
    }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(admin_event_front_desk_path(event), admin_attendance_list_path(event.reload.attendance_list))
  end

  it "keeps the event when a record is created on the spot" do
    post admin_event_front_desk_people_path(event), headers: turbo_stream, params: {
      quick_person: { first_name: "Nina", last_name: "Neige", birth_date: "1990-01-01" }
    }

    expect(response.body).to include(I18n.t("admin.front_desk.cart_row.event.check_in").gsub("'", "&#39;"))
  end

  it "takes a name only: the record, the membership and the visit need no birth date" do
    post admin_event_front_desk_people_path(event), headers: turbo_stream, params: {
      quick_person: { first_name: "Nina", last_name: "Neige", birth_date: "" }
    }
    nina = Person.find_by!(first_name: "Nina", last_name: "Neige")
    expect(response.body).not_to include("[birth_date]")

    post admin_event_front_desk_checkout_path(event), headers: turbo_stream, params: {
      checkout: { payer_id: nina.id, payment_method: "cash", items: { nina.id => { person_id: nina.id, membership_type_id: basic.id, check_in: "1" } } }
    }

    expect(nina.reload).to have_attributes(birth_date: nil, has_active_membership?: true)
    expect(event.reload.attendance_list.attendances.pluck(:person_id)).to eq([ nina.id ])
  end

  it "is closed before the event and long after it" do
    [ 2.days.from_now, 40.days.ago ].each do |date|
      get admin_event_front_desk_path(create(:event, date: date))

      expect(response).to redirect_to(admin_events_path)
    end
  end

  it "is linked from the usual front desk on the day, and from the events page" do
    event
    later = create(:event, name: "Gala de mars", date: 2.days.from_now)

    get admin_front_desk_path
    expect(response.body).to include(admin_event_front_desk_path(event))
    expect(response.body).not_to include("Gala de mars")

    get admin_events_path
    expect(response.body).to include(admin_event_front_desk_path(event))
    expect(response.body).not_to include(admin_event_front_desk_path(later))
  end
end
