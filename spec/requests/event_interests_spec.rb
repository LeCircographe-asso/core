# frozen_string_literal: true

require "rails_helper"

RSpec.describe "EventInterests", type: :request do
  let(:person) { create(:person) }
  let(:user)   { create(:user, person: person) }
  let(:event)  { create(:event, status: :published) }

  before { login_as(user) }

  describe "POST /event_interests" do
    it "enregistre un like et redirige vers l'événement" do
      expect do
        post event_interests_path, params: { id: event.id }
      end.to change(user.event_interests, :count).by(1)
      expect(response).to redirect_to(event)
    end

    it "ne crée aucune présence" do
      expect do
        post event_interests_path, params: { id: event.id }
      end.not_to change(Attendance, :count)
    end

    it "fonctionne même si la personne s'est entraînée le jour même" do
      create(:attendance, person: person, date: Date.current)

      post event_interests_path, params: { id: event.id }

      expect(flash[:notice]).to be_present
      expect(user.is_interested_in?(event.id)).to be(true)
    end

    it "refuse de liker un événement terminé, et la page ne le propose plus" do
      event.update_columns(date: 2.days.ago, ends_at: nil) # rubocop:disable Rails/SkipsModelValidations

      expect { post event_interests_path, params: { id: event.id } }.not_to change(EventInterest, :count)
      expect(flash[:alert]).to eq("Cet événement est terminé.")

      get event_path(event)
      expect(response.body).to include("Cet événement est terminé.")
      expect(Nokogiri::HTML(response.body).css("main form[action*='event_interests']")).to be_empty
    end

    it "refuse de liker un brouillon" do
      draft = create(:event, status: :draft)

      expect do
        post event_interests_path, params: { id: draft.id }
      end.not_to change(EventInterest, :count)
      expect(response).to have_http_status(:not_found)
    end

    it "n'envoie pas d'email (un like ne mérite pas un courrier)" do
      expect do
        post event_interests_path, params: { id: event.id }
      end.not_to have_enqueued_mail(UserMailer)
    end
  end

  describe "DELETE /event_interests/:id" do
    context "avec un like existant" do
      before { create(:event_interest, user: user, event: event) }

      it "supprime le like et redirige vers l'événement" do
        expect { delete event_interest_path(event.id) }.to change(EventInterest, :count).by(-1)
        expect(response).to redirect_to(event)
        expect(response).to have_http_status(:see_other)
        expect(flash[:notice]).to be_present
      end

      it "se retire d'un clic, sans la fenêtre de confirmation des suppressions" do
        get event_path(event)

        form = Nokogiri::HTML(response.body).at_css("#interest_button form")
        expect(form.at_css("input[name='_method']")["value"]).to eq("delete")
        expect(form["data-confirm-ignore"]).to eq("true")
      end
    end

    context "sans like mais avec une présence du jour" do
      before { create(:attendance, person: person, date: Date.current) }

      it "ne supprime pas la présence" do
        expect { delete event_interest_path(event.id) }.not_to change(Attendance, :count)
        expect(flash[:alert]).to be_present
      end
    end
  end

  describe "GET /event_interests/new" do
    it "brings a visitor back to the event once signed in", :aggregate_failures do
      logout
      get event_path(event)
      expect(response.body).to include(%(href="#{new_event_interest_path(event_id: event.to_param)}"))

      get new_event_interest_path(event_id: event.to_param)
      expect(response).to redirect_to(new_session_path)

      post session_path, params: { email_address: user.email_address, password: user.password }
      expect(response).to redirect_to(new_event_interest_url(event_id: event.to_param))
      @current_session = user.sessions.last # request specs read the session from the helper, not the cookie
      follow_redirect!
      expect(response).to redirect_to(event)
      expect(user.event_interests).to be_empty
    end
  end
end
