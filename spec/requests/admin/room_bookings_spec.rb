# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::RoomBookings", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:booking) { create(:room_booking, internal_notes: "Note secrète") }
  let(:message) { ContactMessage.create!(name: "Grace", email: "grace@example.com", category: "creative_hosting", body: "Un projet") }
  let(:valid_params) do
    { project_name: "Duo", contact_name: "Grace", contact_email: "grace@example.com",
      starts_on: Date.current + 3, ends_on: Date.current + 4, status: "in_discussion" }
  end

  it "is closed and hidden from the sidebar while the feature is disabled" do
    login_as(admin)

    get admin_room_bookings_path
    expect(response).to redirect_to(admin_dashboard_index_path)

    get admin_dashboard_index_path
    expect(response.body).not_to include(admin_room_bookings_path)
  end

  describe "when enabled", :room_booking_enabled do
    it "filters requests by progress" do
      create(:room_booking, project_name: "Projet ouvert")
      create(:room_booking, project_name: "Projet refusé", status: :declined)
      create(:room_booking, project_name: "Projet validé", status: :confirmed, daily_start_time: "10:00", daily_end_time: "18:00")
      login_as(admin)

      { "open" => "Projet ouvert", "closed" => "Projet refusé", "confirmed" => "Projet validé" }.each do |filter, name|
        get admin_room_bookings_path(filter: filter)
        expect(response.body.scan(/Projet (?:ouvert|refusé|validé)/).uniq).to eq([ name ])
      end
    end

    it "renders every page without missing translations" do
      booking.update!(contact_message: message)
      login_as(admin)

      [ admin_room_bookings_path, admin_room_booking_path(booking), edit_admin_room_booking_path(booking),
        new_admin_room_booking_path, admin_contact_message_path(message), contact_path ].each do |path|
        get path
        expect(response).to have_http_status(:success)
        expect(response.body).not_to match(/translation missing/i), path
      end
    end

    it "lets an admin adjust the dates and confirm" do
      login_as(admin)

      patch admin_room_booking_path(booking), params: {
        room_booking: { status: "confirmed", starts_on: Date.current + 20, ends_on: Date.current + 21,
                        daily_start_time: "09:00", daily_end_time: "17:30" }
      }

      expect(booking.reload).to have_attributes(status: "confirmed", starts_on: Date.current + 20, updated_by_user: admin)
      expect(booking.daily_end_time.strftime("%H:%M")).to eq("17:30")
    end

    describe "emails to the requester" do
      let(:confirm) { { status: "confirmed", daily_start_time: "09:00", daily_end_time: "17:30" } }

      before { login_as(admin) }

      it "sends the new status's email when the box is left checked" do
        expect { patch admin_room_booking_path(booking), params: { notify_requester: "1", room_booking: confirm } }
          .to have_enqueued_mail(RoomBookingMailer, :confirmed)

        expect(booking.reload.requester_notified_status).to eq("confirmed")
        follow_redirect!
        expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.room_bookings.notified", status: "Confirmée", email: booking.contact_email)))
      end

      it "sends nothing when the box is unchecked, the status is unchanged or has no email" do
        expect { patch admin_room_booking_path(booking), params: { notify_requester: "0", room_booking: confirm } }
          .not_to have_enqueued_mail(RoomBookingMailer)
        expect { patch admin_room_booking_path(booking), params: { notify_requester: "1", room_booking: { project_name: "Autre" } } }
          .not_to have_enqueued_mail(RoomBookingMailer)
        expect { patch admin_room_booking_path(booking), params: { notify_requester: "1", room_booking: { status: "option" } } }
          .not_to have_enqueued_mail(RoomBookingMailer)
      end

      it "sends or sends again the current status's email from the booking page" do
        booking.update!(status: :declined)

        get admin_room_booking_path(booking)
        expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.room_bookings.show.not_notified")))

        expect { post notify_requester_admin_room_booking_path(booking) }.to have_enqueued_mail(RoomBookingMailer, :declined)
        follow_redirect!
        expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.room_bookings.show.notify_again", status: "Refusée")))
      end

      it "joins the team's note to the email and keeps it on the booking page" do
        expect { patch admin_room_booking_path(booking), params: { notify_requester: "1", requester_note: " Clé\r\nà l'accueil ", room_booking: confirm } }
          .to have_enqueued_mail(RoomBookingMailer, :confirmed).with(params: { room_booking: booking, note: "Clé\nà l'accueil" }, args: [])

        expect(booking.reload.requester_notified_note).to eq("Clé\nà l'accueil")
        follow_redirect!
        expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.room_bookings.show.notified_note")))

        post notify_requester_admin_room_booking_path(booking), params: { requester_note: "" }
        expect(booking.reload.requester_notified_note).to be_nil
      end

      it "says when a note was written but no email went out" do
        patch admin_room_booking_path(booking), params: { notify_requester: "0", requester_note: "Clé", room_booking: confirm }

        expect(flash[:notice]).to include(I18n.t("admin.room_bookings.note_not_sent"))
        expect(booking.reload.requester_notified_note).to be_nil
      end

      it "notes nothing as sent while deliveries are switched off" do
        booking.update!(status: :confirmed, daily_start_time: "09:00", daily_end_time: "17:30")
        allow(RoomBookingMailer).to receive(:perform_deliveries).and_return(false)

        expect { post notify_requester_admin_room_booking_path(booking) }.not_to have_enqueued_mail(RoomBookingMailer)
        expect(booking.reload.requester_notified_at).to be_nil
        expect(flash[:alert]).to eq(I18n.t("admin.room_bookings.notify_requester.failed"))
      end

      it "has no email to send while the request is under discussion" do
        booking.update!(status: :in_discussion)

        expect { post notify_requester_admin_room_booking_path(booking) }.not_to have_enqueued_mail(RoomBookingMailer)
        expect(flash[:alert]).to eq(I18n.t("admin.room_bookings.notify_requester.failed"))
      end
    end

    it "shows the message and the needs to an admin" do
      booking.update!(description: "Un duo", technical_needs: "Trapèze fixe", participants_count: 4)
      login_as(admin)

      get admin_room_booking_path(booking)

      expect(response.body).to include("Un duo", "Trapèze fixe", booking.contact_email, "Note secrète")
    end

    it "shows the errors when confirming without hours" do
      login_as(admin)

      patch admin_room_booking_path(booking), params: { room_booking: { status: "confirmed" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(booking.reload).to be_received
    end

    it "adds, changes and removes special days" do
      login_as(admin)
      day = booking.days.create!(date: booking.starts_on, unused: true)

      patch admin_room_booking_path(booking), params: { room_booking: { days_attributes: {
        "0" => { id: day.id, date: day.date, unused: "0", start_time: "09:00", end_time: "11:00", _destroy: "" },
        "1" => { date: booking.ends_on, unused: "1", start_time: "", end_time: "", _destroy: "" },
        "2" => { date: "", unused: "0", start_time: "", end_time: "", _destroy: "" }
      } } }
      expect(booking.reload.days.map { |d| [ d.date, d.unused ] }).to eq([ [ booking.starts_on, false ], [ booking.ends_on, true ] ])

      patch admin_room_booking_path(booking), params: { room_booking: { days_attributes: { "0" => { id: day.id, _destroy: "1" } } } }
      expect(booking.reload.days.map(&:date)).to eq([ booking.ends_on ])

      get admin_room_booking_path(booking)
      expect(response.body).to include(I18n.t("room_bookings.day_unused"))
    end

    it "warns about conflicts, then offers to keep the slot anyway" do
      hours = { daily_start_time: "15:00", daily_end_time: "18:00" }
      create(:room_booking, project_name: "Déjà là", status: :confirmed, **hours)
      create(:event, name: "Grand spectacle", date: booking.starts_on.in_time_zone.change(hour: 16))
      login_as(admin)

      patch admin_room_booking_path(booking), params: { room_booking: { status: "confirmed", **hours } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Déjà là", "Grand spectacle", "room_booking[allow_overlap]")
      expect(response.body).not_to match(/translation missing/i)

      patch admin_room_booking_path(booking), params: { room_booking: { status: "confirmed", allow_overlap: "1", **hours } }
      expect(booking.reload).to be_confirmed

      get admin_room_booking_path(booking)
      expect(response.body).to include("Déjà là")
    end

    it "creates a request from a contact message, once" do
      login_as(admin)

      get new_admin_room_booking_path(contact_message_id: message.id)
      expect(response.body).to include("grace@example.com", "Un projet")

      post admin_room_bookings_path, params: { contact_message_id: message.id, room_booking: valid_params }
      expect(message.reload.room_booking).to have_attributes(project_name: "Duo")
      expect(message).to be_handled

      get new_admin_room_booking_path(contact_message_id: message.id)
      expect(response).to redirect_to(admin_room_booking_path(message.room_booking))
    end

    it "creates a request by hand" do
      login_as(admin)

      expect { post admin_room_bookings_path, params: { room_booking: valid_params } }.to change(RoomBooking, :count).by(1)
    end

    it "shows the week's planning and moves from week to week" do
      monday = Date.current.next_week
      create(:room_booking, project_name: "Duo aérien", status: :confirmed, starts_on: monday + 2, ends_on: monday + 2,
                            daily_start_time: "09:00", daily_end_time: "12:00")
      create(:event, name: "Soirée cabaret", date: (monday + 3).in_time_zone.change(hour: 20))
      login_as(admin)

      get planning_admin_room_bookings_path(week: monday + 4)
      expect(response).to have_http_status(:success)
      expect(response.body).to include("Duo aérien", "09:00 – 12:00", I18n.t("admin.room_bookings.planning.opening_hours"))
      expect(response.body).to include("Soirée cabaret", I18n.t("admin.room_bookings.planning.from", time: "20:00"))
      expect(response.body).to include(planning_admin_room_bookings_path(week: monday - 7), planning_admin_room_bookings_path(week: monday + 7))
      expect(response.body).not_to match(/translation missing/i)

      get planning_admin_room_bookings_path(week: "pas une date")
      expect(response.body).to include(I18n.l(Date.current.beginning_of_week, format: :long))
    end

    describe "the agreed price" do
      let(:page_text) { Nokogiri::HTML(response.body).at_css("article").text.squish }

      before { login_as(admin) }

      def agree_on(price) = patch(admin_room_booking_path(booking), params: { room_booking: { agreed_price_euros: price } })

      it "is kept on the booking, without any payment" do
        expect { agree_on("250,50") }.not_to change(Payment, :count)

        expect(booking.reload.agreed_price_cents).to eq(25_050)
        get admin_room_booking_path(booking)
        expect(page_text).to include("Prix convenu : 250,50 € (repère, pas un paiement)")
      end

      it "tells free from not agreed yet" do
        agree_on("0")
        get admin_room_booking_path(booking)
        expect(page_text).to include("Prix convenu : Gratuit")

        agree_on("")
        expect(booking.reload.agreed_price_cents).to be_nil
      end

      it "refuses an amount it cannot read instead of calling it free" do
        [ "à voir", "-5" ].each do |amount|
          agree_on(amount)
          expect(response).to have_http_status(:unprocessable_content)
        end
        expect(booking.reload.agreed_price_cents).to be_nil
      end

      it "never reaches the company, the volunteers or the public form" do
        booking.update!(agreed_price_cents: 98_700, status: :confirmed, daily_start_time: "10:00", daily_end_time: "18:00")
        mail = RoomBookingMailer.with(room_booking: booking, note: nil).confirmed
        expect(mail.html_part.decoded + mail.text_part.decoded).not_to match(/987|convenu/)

        login_as(create(:user, :volunteer))
        get planning_admin_room_bookings_path(week: booking.starts_on)
        expect(response.body).to include(booking.project_name)
        expect(response.body).not_to match(/987 ?€|convenu/)

        expect(ContactsController::ROOM_BOOKING_FIELDS.grep(/price/)).to be_empty
      end
    end

    describe "for a volunteer" do
      before { login_as(create(:user, :volunteer)) }

      it "keeps the requests away: no list, no booking page, only the planning in the menu" do
        get admin_room_bookings_path
        expect(response).to redirect_to(admin_dashboard_index_path)

        get admin_room_booking_path(booking)
        expect(response).to redirect_to(admin_dashboard_index_path)

        get planning_admin_room_bookings_path
        expect(response.body).to include(planning_admin_room_bookings_path)
        expect(response.body).not_to include(%(href="#{admin_room_bookings_path}"))
      end

      it "shows confirmed bookings only on the planning, without a link to the request" do
        booking.update!(daily_start_time: "10:00", daily_end_time: "18:00")
        confirmed = create(:room_booking, project_name: "Cie confirmée", status: :confirmed, starts_on: booking.starts_on,
                                          ends_on: booking.starts_on, daily_start_time: "19:00", daily_end_time: "22:00")

        get planning_admin_room_bookings_path(week: booking.starts_on)
        expect(response).to have_http_status(:success)
        expect(response.body).to include("Cie confirmée", "19:00 – 22:00", I18n.t("admin.room_bookings.planning.intro_confirmed"))
        expect(response.body).not_to include(booking.project_name, admin_room_booking_path(confirmed), confirmed.contact_email)
      end

      it "refuses every write" do
        patch admin_room_booking_path(booking), params: { room_booking: { status: "declined" } }
        expect(booking.reload).to be_received

        expect { post admin_room_bookings_path, params: { room_booking: valid_params } }.not_to change(RoomBooking, :count)
        expect { post notify_requester_admin_room_booking_path(booking) }.not_to have_enqueued_mail(RoomBookingMailer)
      end
    end
  end
end
