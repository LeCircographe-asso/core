# frozen_string_literal: true

module FilePickerHelper
  # Browsers write « Choose File / No file chosen » in their own language, not the page's, and nothing
  # can change that text. The real field stays on top, transparent (click, keyboard, drag and drop,
  # `required` message and screen readers keep working), over our own button and file name.
  #
  #   <%= file_picker form.file_field(:logo, accept: "image/*") %>
  def file_picker(field, multiple: false)
    tag.div class: "file-picker",
            data: { controller: "file-picker", action: "change->file-picker#show",
                    file_picker_many_value: t("file_picker.many"), file_picker_none_value: t("file_picker.none") } do
      safe_join([
        field,
        tag.span(t(multiple ? "file_picker.choose_many" : "file_picker.choose"), class: "file-picker-button", aria: { hidden: true }),
        tag.span(t("file_picker.none"), class: "file-picker-name", aria: { hidden: true }, data: { file_picker_target: "name" })
      ])
    end
  end
end
