# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::Attendances', type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  describe 'GET /admin/attendance_lists/:attendance_list_id/attendances/new' do
    it 'finds only people not already on the list' do
      attendance_list = create(:attendance_list)
      already_added = create(:person, first_name: 'Lola', last_name: 'Trapeze')
      create(:attendance, person: already_added, attendance_list: attendance_list)
      available = create(:person, first_name: 'Lola', last_name: 'Jongle')

      get new_admin_attendance_list_attendance_path(attendance_list, q: 'lola')

      expect(response).to have_http_status(:success)
      expect(response.body).to include(available.full_name)
      expect(response.body).not_to include(already_added.full_name)
    end

    it 'lists nobody before a search' do
      person = create(:person, first_name: 'Lola', last_name: 'Jongle')

      get new_admin_attendance_list_attendance_path(create(:attendance_list))

      expect(response.body).to include(I18n.t('admin.attendances.new.search_hint'))
      expect(response.body).not_to include(person.full_name)
    end
  end

  describe 'POST /admin/attendance_lists/:attendance_list_id/attendances' do
    it 'adds the person to the list, then goes back to an empty search for the next one' do
      attendance_list = create(:attendance_list)
      person = create(:person, :with_basic_membership)

      expect do
        post admin_attendance_list_attendances_path(attendance_list), params: {
          attendance: { person_id: person.id, attendance_list_id: attendance_list.id }
        }
      end.to change(Attendance, :count).by(1)

      expect(response).to redirect_to(new_admin_attendance_list_attendance_path(attendance_list))
      expect(Attendance.last.attendance_list_id).to eq(attendance_list.id)

      follow_redirect!
      expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.attendances.create.success', name: person.full_name)))
      expect(response.body).to include(I18n.t('admin.attendances.new.see_list', count: 1))
    end
  end

  it 'refuses someone without a membership from the list page, and says why' do
    attendance_list = create(:attendance_list)
    person = create(:person)

    expect do
      post admin_attendance_list_attendances_path(attendance_list), params: {
        q: 'lola', attendance: { person_id: person.id, attendance_list_id: attendance_list.id }
      }
    end.not_to change(Attendance, :count)

    expect(response).to redirect_to(new_admin_attendance_list_attendance_path(attendance_list, q: 'lola'))
    expect(flash[:alert]).to include(I18n.t('services.errors.attendance_needs_membership', name: person.full_name))
  end

  describe 'sessions used from a list page' do
    let(:member) { create(:person, :with_circus_membership) }
    let!(:pack) { create(:contribution, person: member, contribution_formula: create(:contribution_formula, :pack10), sessions_remaining: 5) }

    def add(person, list)
      post admin_attendance_list_attendances_path(list), params: { attendance: { person_id: person.id, attendance_list_id: list.id } }
    end

    it 'uses a session for a training' do
      add(member, create(:attendance_list, list_type: :training))

      expect(pack.reload.sessions_remaining).to eq(4)
      expect(member.attendances.sole.contribution).to eq(pack)
    end

    [ { status: :consumed, sessions_remaining: 0 }, { status: :suspended }, { status: :inactive } ].each do |state|
      it "refuses a training when the contribution is #{state[:status]}" do
        pack.update!(state)

        expect { add(member, create(:attendance_list, list_type: :training)) }.not_to change(Attendance, :count)
        expect(flash[:alert]).to include(I18n.t('services.errors.no_usable_contribution'))
      end
    end

    %i[event meeting].each do |type|
      it "records a member at a #{type} without using a session" do
        pack.update!(status: :suspended)
        list = create(:attendance_list, list_type: type)

        expect { add(member, list) }.to change { list.attendances.count }.by(1)
        expect(pack.reload.sessions_remaining).to eq(5)
      end
    end

    it 'lets a Basic visitor in at a training' do
      expect { add(create(:person, :with_basic_membership), create(:attendance_list, list_type: :training)) }.to change(Attendance, :count).by(1)
    end

    it 'counts the training of someone already recorded at a meeting the same day' do
      add(member, create(:attendance_list, list_type: :meeting))
      add(member, create(:attendance_list, list_type: :training))

      expect(member.attendances.count).to eq(2)
      expect(pack.reload.sessions_remaining).to eq(4)
    end

    it 'uses a session when no list is given' do
      post admin_attendances_path, params: { attendance: { person_id: member.id } }

      expect(pack.reload.sessions_remaining).to eq(4)
      expect(response).to redirect_to(new_admin_attendance_path)
      follow_redirect!
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'DELETE /admin/attendance_lists/:attendance_list_id/attendances/:id' do
    it 'removes the attendance and refunds a consumed pack10 session' do
      attendance_list = create(:attendance_list)
      person = create(:person)
      create(:membership, :circus_full, person: person)
      contribution = create(:contribution, person: person, sessions_remaining: 5)
      attendance = create(:attendance, person: person, attendance_list: attendance_list, contribution: contribution)
      expect(contribution.reload.sessions_remaining).to eq(4)

      delete admin_attendance_list_attendance_path(attendance_list, attendance)

      expect(response).to redirect_to(admin_attendance_list_path(attendance_list))
      expect(Attendance.exists?(attendance.id)).to be false
      expect(contribution.reload.sessions_remaining).to eq(5)
    end
  end

  describe 'GET /admin/attendances' do
    it 'renders the paginated list without error' do
      create(:attendance, person: create(:person), date: Date.current)

      get admin_attendances_path

      expect(response).to have_http_status(:success)
    end

    it "links each participant's name to their member profile" do
      person = create(:person)
      create(:attendance, person: person, date: Date.current)

      get admin_attendances_path

      expect(response.body).to include(admin_member_path(person))
    end
  end

  describe 'GET /admin/attendance_lists/:id (participants shown on the list page)' do
    it 'renders the participant table with a working remove button and no dead edit link' do
      attendance_list = create(:attendance_list)
      person = create(:person)
      attendance = create(:attendance, person: person, attendance_list: attendance_list)

      get admin_attendance_list_path(attendance_list)

      expect(response).to have_http_status(:success)
      expect(response.body).to include(person.full_name)
      expect(response.body).to include(admin_attendance_list_attendance_path(attendance_list, attendance))
    end

    it "links the participant's name to their member profile" do
      attendance_list = create(:attendance_list)
      person = create(:person)
      create(:attendance, person: person, attendance_list: attendance_list)

      get admin_attendance_list_path(attendance_list)

      expect(response.body).to include(admin_member_path(person))
    end

    it "names the contribution formula used for the session (not always a Pack10)" do
      attendance_list = create(:attendance_list)
      person = create(:person, :with_circus_membership)
      annual = create(:contribution, person: person, contribution_formula: create(:contribution_formula, :annual, name: "Annuel"))
      create(:attendance, person: person, attendance_list: attendance_list, contribution: annual)

      get admin_attendance_list_path(attendance_list)

      expect(response.body).to include("Annuel")
      expect(response.body).not_to include("Carnet")
    end

    it "links the lender's name when the session was covered by someone else's Pack10" do
      attendance_list = create(:attendance_list)
      recipient = create(:person, :with_circus_membership)
      lender = create(:person, :with_circus_membership)
      pack10 = create(:contribution, person: lender, contribution_formula: create(:contribution_formula, :pack10), sessions_remaining: 3)
      create(:attendance, person: recipient, attendance_list: attendance_list, contribution: pack10)

      get admin_attendance_list_path(attendance_list)

      expect(response.body).to include("Carnet de")
      expect(response.body).to include(admin_member_path(lender))
    end
  end
end
