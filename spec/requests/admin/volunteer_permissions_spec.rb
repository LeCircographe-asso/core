# frozen_string_literal: true

require "rails_helper"

# Server-side guards for the volunteer role.
#
# Reference: docs/domain/role_permissions.md, plus the product decisions taken
# while writing this spec (2026-11-26):
#   - payments: a volunteer may RECORD a payment, but not update, cancel,
#     restore or process one;
#   - donations: a volunteer may record a donation;
#   - front desk (2026-12-01): volunteers create members (with no staff
#     role) and edit their record, sell memberships and contributions, and
#     use the notepad and announce an exceptional closure; they may email the activation
#     link (the person creates the account). The web account (login email, role),
#     the FAQ, the data health report and donation receipts stay admin-only.
#     They may offer a membership with a reason (memberships.offer); offering
#     anything else stays admin-only (People::OfferPolicy / items.offer), like
#     the blog and opening hours.
#
# Each "forbidden" example asserts on persisted state, not on a specific
# redirect: whatever the guard looks like, the write must not happen.
RSpec.describe "Volunteer permissions in the admin zone", type: :request do
  let(:volunteer) { create(:user, :volunteer) }

  before { login_as(volunteer) }

  describe "members (Admin::MembersController)" do
    it "can create a member" do
      expect do
        post admin_members_path, params: {
          member: { person: { first_name: "Jane", last_name: "Doe", birth_date: "1990-01-01", email: "jane.doe@example.test" } }
        }
      end.to change(Person, :count).by(1)
    end

    it "can create a member with a web account that has no role" do
      post admin_members_path, params: {
        member: {
          create_web_account: "1", system_role: "no_role", email_address: "jane.doe@example.test",
          person: { first_name: "Jane", last_name: "Doe", birth_date: "1990-01-01", email: "jane.doe@example.test" }
        }
      }

      expect(User.find_by(email_address: "jane.doe@example.test")).to be_no_role
    end

    it "cannot create a member with a staff role" do
      expect do
        post admin_members_path, params: {
          member: {
            create_web_account: "1", system_role: "volunteer", email_address: "jane.doe@example.test",
            person: { first_name: "Jane", last_name: "Doe", birth_date: "1990-01-01", email: "jane.doe@example.test" }
          }
        }
      end.not_to change(User, :count)
    end

    it "can update a member's personal data" do
      person = create(:person, first_name: "Original")

      patch admin_member_profile_path(person), params: { person: { first_name: "Changed" } }

      expect(person.reload.first_name).to eq("Changed")
    end

    it "cannot update a member's web account" do
      person = create(:person, :with_user)
      original_email = person.user.email_address

      patch admin_member_profile_path(person), params: { person: { email_address: "changed@example.test" } }

      expect(person.user.reload.email_address).to eq(original_email)
    end

    it "cannot change their own login email from the admin zone" do
      original_email = volunteer.email_address

      patch admin_member_profile_path(volunteer.person), params: { person: { email_address: "changed@example.test" } }

      expect(volunteer.reload.email_address).to eq(original_email)
    end

    it "cannot archive a member" do
      person = create(:person)

      delete admin_member_path(person)

      expect(person.reload).not_to be_archived
    end

    it "can invite a member to activate their space, without creating the account" do
      person = create(:person, email: "no-account@example.test")

      expect do
        post invite_account_admin_member_path(person)
      end.to have_enqueued_mail(AccountActivationMailer, :invite).with(person)

      expect(person.reload).to have_attributes(user: nil, account_invitation_sent_at: be_present)
      expect(response).to redirect_to(admin_member_path(person))
    end

    it "gets an alert when the member already has an account" do
      person = create(:person, email: "has-account@example.test")
      create(:user, person: person, email_address: "has-account@example.test")

      expect { post invite_account_admin_member_path(person) }.not_to have_enqueued_mail(AccountActivationMailer, :invite)

      expect(flash[:alert]).to eq(I18n.t("account_activations.inviter.unavailable"))
    end
  end

  describe "payments (Admin::PaymentsController)" do
    let(:person) { create(:person) }

    it "cannot update a payment" do
      payment = create(:payment, :success, person: person, total_cents: 1500)

      patch admin_payment_path(payment), params: { payment: { total_cents: "99" } }

      expect(payment.reload.total_cents).to eq(1500)
    end

    it "cannot cancel a payment" do
      payment = create(:payment, :success, person: person)

      delete admin_payment_path(payment)

      expect(payment.reload).not_to be_cancel
    end

    it "cannot restore a cancelled payment" do
      payment = create(:payment, :cancel, person: person)

      post restore_admin_payment_path(payment)

      expect(payment.reload).to be_cancel
    end
  end

  describe "donations (Admin::FrontDesk::CheckoutsController)" do
    it "can record a donation" do
      person = create(:person)

      expect do
        post admin_front_desk_checkout_path, headers: { "Accept" => "text/vnd.turbo-stream.html" }, params: {
          checkout: { payer_id: person.id, payment_method: "cash", donation_euros: "5" }
        }
      end.to change(Payment, :count).by(1)
    end
  end

  describe "membership corrections (Admin::MembershipsController)" do
    let(:person) { create(:person) }
    let(:membership_type) { create(:membership_type) }

    it "cannot update a membership" do
      membership = create(:membership, person: person, membership_type: membership_type, status: :active)
      other_type = create(:membership_type)

      patch admin_member_membership_path(person), params: { membership: { membership_type_id: other_type.id } }

      expect(membership.reload.membership_type).to eq(membership_type)
    end

    it "cannot deactivate a membership" do
      membership = create(:membership, person: person, membership_type: membership_type, status: :active)

      delete admin_member_membership_path(person)

      expect(membership.reload).to be_active
    end
  end

  describe "sales (Admin::FrontDesk::CheckoutsController)" do
    let(:person) { create(:person) }
    let(:circus) { create(:membership_type, :circus) }
    let(:formula) { create(:contribution_formula, :pack10) }

    def sell(item, **payment)
      post admin_front_desk_checkout_path, headers: { "Accept" => "text/vnd.turbo-stream.html" }, params: {
        checkout: { payer_id: person.id, payment_method: "cash", items: { person.id => { person_id: person.id, **item } }, **payment }
      }
    end

    it "can sell a membership and a contribution" do
      expect { sell({ membership_type_id: circus.id, contribution_formula_id: formula.id }) }
        .to change(Membership, :count).by(1).and change(Contribution, :count).by(1)
    end

    it "can offer a membership, with a reason only" do
      expect { sell({ membership_type_id: circus.id }, payment_method: "offered", offer_reason: "") }.not_to change(Membership, :count)
      expect { sell({ membership_type_id: circus.id }, payment_method: "offered", offer_reason: "Solidarity") }.to change(Membership, :count).by(1)
      expect(person.payments.sole).to have_attributes(total_cents: 0, offer_reason: "Solidarity")
    end

    it "cannot offer a contribution" do
      create(:membership, :active, :current, person: person, membership_type: circus)

      expect { sell({ contribution_formula_id: formula.id }, payment_method: "offered", offer_reason: "Solidarity") }
        .not_to change(Contribution, :count)
    end
  end

  describe "blogs (Admin::BlogsController)" do
    it "cannot create a blog post" do
      expect do
        post admin_blogs_path, params: { blog: { title: "Volunteer post", content: "Hello" } }
      end.not_to change(Blog, :count)
    end

    it "cannot update a blog post" do
      blog = create(:blog, title: "Original")

      patch admin_blog_path(blog), params: { blog: { title: "Changed" } }

      expect(blog.reload.title).to eq("Original")
    end

    it "cannot delete a blog post" do
      blog = create(:blog)

      expect { delete admin_blog_path(blog) }.not_to change(Blog, :count)
    end
  end

  describe "opening hours (Admin::OpeningHoursController)" do
    it "cannot replace the weekly schedule" do
      create(:opening_hour, day: :lundi, open_at: "14:00", close_at: "22:00", updated_by_user: create(:user, :admin))
      valid_week = %w[mardi mercredi jeudi vendredi samedi dimanche].each_with_object({}) do |day, params|
        params.merge!("open_hour_#{day}" => "14", "open_minute_#{day}" => "0",
                      "close_hour_#{day}" => "22", "close_minute_#{day}" => "0")
      end

      patch admin_opening_hours_path, params: valid_week.merge(closed_lundi: "1")

      expect(OpeningHour.find_by(day: :lundi)).not_to be_closed
    end
  end

  describe "site and data screens (2026-12-01)" do
    it "cannot write a FAQ entry" do
      expect do
        post admin_faqs_path, params: { faq: { question: "Q ?", answer: "R.", label: "adhesion" } }
      end.not_to change(Faq, :count)
    end

    it "cannot read the data health report" do
      get admin_health_reports_path

      expect(response).to redirect_to(admin_dashboard_index_path)
    end

    it "cannot issue a donation receipt" do
      payment = create(:payment, status: :success)
      create(:payment_line, payment: payment, item_type: "Donation", item_id: payment.id, amount_cents: 1000, description: "Don")

      expect { post admin_payment_donation_receipt_path(payment) }.not_to change(DonationReceipt, :count)
    end

    it "is not shown the receipt button it could not use" do
      payment = create(:payment, status: :success)
      create(:payment_line, payment: payment, item_type: "Donation", item_id: payment.id, amount_cents: 1000, description: "Don")

      get admin_payments_path(period: "all")

      expect(response.body).to include("payment_row_#{payment.id}")
      expect(response.body).not_to include(admin_payment_donation_receipt_path(payment))
    end

    # Decision of 2026-12-22: a closure shows on the public site, it is an admin's call.
    it "cannot announce an exceptional closure" do
      patch admin_exceptional_closure_path, params: { active: "1", label: "Fermé", ends_on: (Date.current + 3).to_s }

      expect(response).to redirect_to(admin_dashboard_index_path)
      expect(ExceptionalClosure.current).not_to be_in_effect
    end
  end

  describe "attendance lists (Admin::AttendanceListsController)" do
    it "can create a list but cannot delete a whole one" do
      expect do
        post admin_attendance_lists_path, params: { attendance_list: { name: "Créneau du soir", list_type: "training", status: "open", start_date: Date.current } }
      end.to change(AttendanceList, :count).by(1)

      list = AttendanceList.last
      delete admin_attendance_list_path(list)

      expect(response).to redirect_to(admin_dashboard_index_path)
      expect(AttendanceList.exists?(list.id)).to be(true)
    end
  end

  describe "notepad (Admin::NotepadsController)" do
    it "can write in the notepad" do
      Notepad.current.update!(body: "Original")

      patch admin_notepad_path, params: { notepad: "Changed by volunteer" }

      expect(Notepad.current.body).to eq("Changed by volunteer")
      expect(Notepad.current.updated_by).to eq(volunteer)
    end
  end
end
