# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::ExceptionalClosures::Announcements", :push_notifications, type: :request do
  let(:admin) { create(:user, :admin) }
  let(:closure) { ExceptionalClosure.current }
  let(:body) { "Vacances d'été : le lieu est fermé jusqu'au #{I18n.l(Date.current + 10, format: :long)}." }
  let!(:circus_device) { create(:push_subscription, user: create(:user, person: create(:person, :with_circus_membership))) }

  before do
    basic = create(:person)
    create(:membership, :basic, person: basic)
    former = create(:person)
    create(:membership, person: former, membership_type: create(:membership_type, :circus), started_at: 1.year.ago, ended_at: Date.yesterday)
    [ basic, former ].each { |person| create(:push_subscription, user: create(:user, person:)) }
    login_as(admin)
  end

  def close_place(**) = patch(admin_exceptional_closure_path, params: { active: "1", label: "Vacances d'été", ends_on: (Date.current + 10).to_s, ** })
  def announce(text = body) = post(admin_exceptional_closure_announcement_path, params: { body: text })

  it "sends nothing when the closure is saved, then shows the text, the number of people and a confirmation" do
    expect { close_place }.not_to have_enqueued_job(PushNotificationJob)

    get admin_opening_hours_path
    page = Nokogiri::HTML(response.body)
    expect(page.at_css("section[aria-labelledby=closure-announcement-heading] blockquote").text).to include(body)
    expect(page.at_css("section[aria-labelledby=closure-announcement-heading]").text).to include("1 adhérent Cirque sur 1 a activé")
    expect(page.at_css("form[action='#{admin_exceptional_closure_announcement_path}']")["data-turbo-confirm"])
      .to include("une notification va partir tout de suite", "1 adhérent Cirque")
  end

  it "notifies the running Circus members only, and writes it to the journal" do
    close_place

    expect { announce }.to have_enqueued_job(PushNotificationJob).once
      .with(circus_device, title: "Fermeture exceptionnelle", body:, path: "/")
    expect(flash[:notice]).to eq(I18n.t("admin.exceptional_closures.announcements.create.sent"))
    expect(JournalEntry.last).to have_attributes(event: "exceptional_closure.announced", actor: admin, data: { "recipients" => 1, "message" => body })
  end

  it "sends once, until the closure changes" do
    close_place
    announce
    expect { announce }.not_to have_enqueued_job(PushNotificationJob)

    close_place # saved again as it was
    expect { announce }.not_to have_enqueued_job(PushNotificationJob)

    close_place(label: "Travaux")
    expect { announce(closure.reload.announcement_body) }.to have_enqueued_job(PushNotificationJob).once
  end

  it "sends nothing when the text read is no longer the right one, or when the place is open" do
    close_place(label: "Travaux")
    expect { announce }.not_to have_enqueued_job(PushNotificationJob)
    expect(flash[:alert]).to eq(I18n.t("admin.exceptional_closures.announcements.create.changed"))

    patch admin_exceptional_closure_path, params: { active: "0" }
    expect { announce(closure.reload.announcement_body) }.not_to have_enqueued_job(PushNotificationJob)
    expect(closure.reload.announced_at).to be_nil
  end

  it "offers nothing to send when no Circus member turned notifications on" do
    circus_device.destroy!
    close_place
    get admin_opening_hours_path

    expect(response.body).to include(I18n.t("admin.exceptional_closures.announcement.nobody").gsub("'", "&#39;"))
    expect { announce }.not_to have_enqueued_job(PushNotificationJob)
    expect(closure.reload.announced_at).to be_nil
  end

  it "neither shows nor sends anything while the switch is off" do
    close_place
    FeatureFlag.switch!(:push_notifications, enabled: false, by: nil)
    get admin_opening_hours_path

    expect(response.body).not_to include("closure-announcement-heading")
    expect { announce }.not_to have_enqueued_job(PushNotificationJob)
    expect(closure.reload.announced_at).to be_nil
  end

  it "is for admins: a volunteer can close the place, but neither sees nor sends the notification" do
    logout
    login_as(create(:user, :volunteer))
    close_place
    expect(closure.reload).to be_in_effect

    get admin_opening_hours_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("closure-announcement-heading")
    expect { announce }.not_to have_enqueued_job(PushNotificationJob)
    expect(response).to redirect_to(admin_dashboard_index_path)
    expect(closure.reload.announced_at).to be_nil
  end

  it "is refused to a member" do
    close_place
    logout
    login_as(circus_device.user)

    expect { announce }.not_to have_enqueued_job(PushNotificationJob)
  end
end
