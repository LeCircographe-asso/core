# frozen_string_literal: true

module Admin
  module HealthReportsHelper
    # [texte, lien ou nil] d'un élément trouvé par un contrôle de Admin::HealthReport.
    def health_report_item(item)
      case item
      when User then [ item.email_address, nil ]
      when Person then [ "#{item.full_name} · #{item.email.presence || item.phone}", admin_duplicates_path ]
      when Payment then [ payment_summary_text(item), admin_payment_path(item) ]
      when PaymentLine then [ payment_summary_text(item.payment), admin_payment_path(item.payment) ]
      when Admin::HealthReport::ContributionIssue
        [ "#{item.contribution.person.full_name} · #{item.message}", admin_member_path(item.contribution.person) ]
      end
    end

    private

    def payment_summary_text(payment)
      text = "#{l(payment.created_at.to_date)} · #{payment.person.full_name} · #{euros(payment.total_cents)}"
      return text unless payment.has_attribute?(:lines_total_cents)

      "#{text} (#{t("admin.health_reports.index.lines_total", total: euros(payment[:lines_total_cents]))})"
    end
  end
end
