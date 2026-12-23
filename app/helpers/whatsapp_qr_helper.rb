# frozen_string_literal: true

# QR code of the WhatsApp group, drawn from its link (gem rqrcode) and kept in the cache per link.
module WhatsappQrHelper
  def whatsapp_qr_svg(url)
    return if url.blank?

    svg = Rails.cache.fetch([ "whatsapp_qr", url ], expires_in: 1.week) do
      RQRCode::QRCode.new(url).as_svg(viewbox: true, module_size: 4, standalone: true, use_path: true,
                                      svg_attributes: { role: "img", "aria-label": I18n.t("views.shared.whatsapp_qr_modal.qr_alt") })
    end
    svg.html_safe # rubocop:disable Rails/OutputSafety -- built by the gem from a validated link
  end
end
