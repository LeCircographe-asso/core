# frozen_string_literal: true

require "rails_helper"

# Public contact form (lot 2, C1–C4): every message is stored, then the team is notified.
RSpec.describe "Contacts", type: :request do
  let(:params) { { name: "Jane Doe", email: " Jane@Example.com ", category: "partnership", message: "Un projet commun ?" } }

  around do |example|
    keys = %w[CONTACT_EMAIL_GENERAL CONTACT_EMAIL_PARTNERSHIP CONTACT_EMAIL_CREATIVE_HOSTING CONTACT_EMAIL_RESIDENCE]
    previous = keys.index_with { |key| ENV.fetch(key, nil) }
    keys.each { |key| ENV.delete(key) }
    ENV["CONTACT_EMAIL_GENERAL"] = "general@example.com"
    example.run
  ensure
    previous.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
  end

  it "stores the message, links the matching record and notifies the team" do
    person = create(:person, email: "jane@example.com")

    expect { post submit_contact_path, params: params, as: :turbo_stream }
      .to change(ContactMessage, :count).by(1).and have_enqueued_mail(ContactMailer, :new_message)

    message = ContactMessage.last
    expect(message).to have_attributes(email: "jane@example.com", category: "partnership", body: "Un projet commun ?",
                                       person: person, status: "pending")
    expect(message.recipient_email).to eq("general@example.com")
    expect(response.body).to include(I18n.t("contacts.create.success_title"))
    # Clears the error left by a previous attempt.
    expect(response.body).to include(%(<turbo-stream action="update" target="#{ProfileSectionDomIds::FLASH_FRAME}"><template></template>))
  end

  it "notifies the devices of the accounts that handle messages, without the name nor the text", :push_notifications do
    admin_device = create(:push_subscription, user: create(:user, :admin))
    create(:push_subscription, user: create(:user, :volunteer))
    create(:push_subscription)
    ENV.delete("CONTACT_EMAIL_GENERAL") # no email goes out, the notification still does

    expect { post submit_contact_path, params: params, as: :turbo_stream }.to have_enqueued_job(PushNotificationJob).once
      .with(admin_device, title: "Nouveau message de contact", body: I18n.t("contact_messages.categories.partnership"),
                          path: "/admin/contact_messages/#{ContactMessage.maximum(:id).to_i + 1}")
  end

  it "routes to the category inbox when configured, legacy residence included" do
    ENV["CONTACT_EMAIL_CREATIVE_HOSTING"] = "hosting@example.com"

    post submit_contact_path, params: params.merge(category: "residence"), as: :turbo_stream

    expect(ContactMessage.last).to have_attributes(category: "creative_hosting", recipient_email: "hosting@example.com")
  end

  it "keeps the message in the admin inbox when no inbox is configured" do
    ENV.delete("CONTACT_EMAIL_GENERAL")

    expect { post submit_contact_path, params: params, as: :turbo_stream }
      .to change(ContactMessage, :count).by(1)
      .and not_have_enqueued_mail(ContactMailer, :new_message)

    expect(response.body).to include(I18n.t("contacts.create.success_title"))
  end

  it "keeps a single stored message and answers success when the notification cannot be enqueued" do
    allow(ContactMailer).to receive(:new_message).and_return(instance_double(ActionMailer::MessageDelivery, deliver_later: false))

    expect { post submit_contact_path, params: params, as: :turbo_stream }.to change(ContactMessage, :count).by(1)

    expect(response.body).to include(I18n.t("contacts.create.success_title"))
  end

  it "shows validation errors in the flash frame and stores nothing" do
    expect do
      post submit_contact_path, params: params.merge(email: "not-an-email", message: ""), as: :turbo_stream
    end.not_to change(ContactMessage, :count)

    expect(response.body).to include(%(action="update" target="#{ProfileSectionDomIds::FLASH_FRAME}"))
  end

  it "keeps what was typed when the hourly limit refuses the message" do
    5.times { post submit_contact_path, params: params, as: :turbo_stream }

    expect do
      post submit_contact_path, params: params.merge(message: "Mon long message"), as: :turbo_stream
    end.not_to change(ContactMessage, :count)

    expect(response.body).to include(I18n.t("contacts.create.rate_limited"), 'value="Jane Doe"', "Mon long message")
  end

  it "fakes success for bots that fill the honeypot" do
    expect do
      post submit_contact_path, params: params.merge(website: "http://spam.example"), as: :turbo_stream
    end.not_to change(ContactMessage, :count)

    expect(response.body).to include(I18n.t("contacts.create.success_title"))
  end

  it "redirects the HTML format to the contact page" do
    post submit_contact_path, params: params

    expect(response).to redirect_to(contact_path)
  end

  it "prefills the form for a signed-in member" do
    user = create(:user, person: create(:person, first_name: "Ada", last_name: "Lovelace"))
    login_as(user)

    get contact_path

    expect(response.body).to include('value="Ada Lovelace"', %(value="#{user.email_address}"))
  end

  describe "room request" do
    let(:hosting_params) { params.merge(category: "creative_hosting", room_booking: booking_params) }
    let(:booking_params) do
      { project_name: "Cie du Vent", starts_on: Date.current + 10, ends_on: Date.current + 12,
        daily_start_time: "10:00", daily_end_time: "18:00", participants_count: "4", technical_needs: "Trapèze" }
    end

    it "ignores the details while the feature is disabled" do
      expect { post submit_contact_path, params: hosting_params, as: :turbo_stream }
        .to change(ContactMessage, :count).by(1).and not_change(RoomBooking, :count)

      get contact_path
      expect(response.body).not_to include("room_booking[project_name]")
    end

    context "when enabled", :room_booking_enabled do
      it "stores the message and one received request" do
        expect { post submit_contact_path, params: hosting_params, as: :turbo_stream }
          .to change(ContactMessage, :count).by(1).and change(RoomBooking, :count).by(1)

        expect(RoomBooking.last).to have_attributes(
          contact_message: ContactMessage.last, contact_email: "jane@example.com", description: "Un projet commun ?",
          project_name: "Cie du Vent", participants_count: 4, status: "received"
        )
      end

      it "sends the requester an acknowledgement with the request's summary" do
        expect { post submit_contact_path, params: hosting_params, as: :turbo_stream }
          .to have_enqueued_mail(RoomBookingMailer, :received)

        expect(RoomBooking.last).to have_attributes(requester_notified_status: "received", requester_notified_at: be_present)
      end

      it "announces the request to the team's devices and opens the booking, not the message", :push_notifications do
        admin_device = create(:push_subscription, user: create(:user, :admin))
        create(:push_subscription, user: create(:user, :volunteer))

        expect { post submit_contact_path, params: hosting_params, as: :turbo_stream }.to have_enqueued_job(PushNotificationJob).once
        expect(PushNotificationJob).to have_been_enqueued.with(
          admin_device, title: "Nouvelle demande de salle", path: admin_room_booking_path(RoomBooking.last),
                        body: "Du #{I18n.l(Date.current + 10, format: :long)} au #{I18n.l(Date.current + 12, format: :long)}"
        )

        hosting_params[:room_booking] = booking_params.merge(ends_on: booking_params[:starts_on])
        expect { post submit_contact_path, params: hosting_params, as: :turbo_stream }.to have_enqueued_job(PushNotificationJob).once
          .with(admin_device, hash_including(body: I18n.l(Date.current + 10, format: :long)))
      end

      it "sends no acknowledgement for a plain message" do
        expect { post submit_contact_path, params: params.merge(category: "creative_hosting"), as: :turbo_stream }
          .not_to have_enqueued_mail(RoomBookingMailer)
      end

      it "cannot be confirmed by the visitor" do
        hosting_params[:room_booking] = booking_params.merge(status: "confirmed", internal_notes: "x")

        post submit_contact_path, params: hosting_params, as: :turbo_stream

        expect(RoomBooking.last).to have_attributes(status: "received", internal_notes: nil)
      end

      it "stores nothing and keeps what was typed when the dates are wrong" do
        hosting_params[:room_booking] = booking_params.merge(starts_on: Date.yesterday)

        expect { post submit_contact_path, params: hosting_params, as: :turbo_stream }
          .to not_change(ContactMessage, :count).and not_change(RoomBooking, :count)

        expect(response.body).to include("Cie du Vent", I18n.t("activerecord.errors.models.room_booking.attributes.starts_on.in_past"))
      end

      it "refuses an endless period" do
        hosting_params[:room_booking] = booking_params.merge(ends_on: "9999-12-31")

        expect { post submit_contact_path, params: hosting_params, as: :turbo_stream }.not_to change(RoomBooking, :count)
      end

      it "stores the message alone without details or with a forged value" do
        [ params.merge(category: "creative_hosting"), hosting_params.merge(room_booking: "x"),
          hosting_params.merge(category: "general") ].each do |submitted|
          expect { post submit_contact_path, params: submitted, as: :turbo_stream }
            .to change(ContactMessage, :count).by(1).and not_change(RoomBooking, :count)
        end
      end

      it "shows the fields only for that topic, hidden and disabled at first" do
        get contact_path

        fieldset = response.parsed_body.at_css("fieldset[data-category-fields-target]")
        expect(fieldset.attributes).to include("hidden", "disabled")
        expect(fieldset.css("[name]").pluck("name")).to match_array(
          ContactsController::ROOM_BOOKING_FIELDS.map { |name| "room_booking[#{name}]" }
        )
      end
    end
  end
end
