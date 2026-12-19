# frozen_string_literal: true

# Turbo Stream responses for the sections of the member space that save from a window (contact details,
# sign-in email). Replacing the section closes its window; on an error only the window's content changes.
module ProfileSectionTurboStreams
  extend ActiveSupport::Concern

  private

  def profile_contact_section_update_streams(user)
    [
      turbo_stream.replace(ProfileSectionDomIds::CONTACT_SECTION, partial: "users/contact_section", locals: { user: }),
      profile_welcome_banner_action(user),
      profile_flash_update_action
    ]
  end

  def profile_contact_form_error_stream(user)
    turbo_stream.update(ProfileSectionDomIds::CONTACT_FORM, partial: "users/coordinates_form", locals: { user: })
  end

  def profile_sign_in_section_update_streams(user)
    [
      turbo_stream.replace(ProfileSectionDomIds::ACCOUNT_SECTION, partial: "settings/sign_in_section", locals: { user: }),
      profile_flash_update_action
    ]
  end

  # Ticks the step just done, or removes the banner after the last one.
  def profile_welcome_banner_action(user)
    return turbo_stream.remove("welcome_banner") unless user.show_welcome?

    turbo_stream.replace("welcome_banner", partial: "users/welcome_banner", locals: { user: })
  end

  # update, not replace: the partial has no wrapper, so a replace would leave no place for the next message.
  def profile_flash_update_action
    turbo_stream.update(ProfileSectionDomIds::FLASH_FRAME, partial: "shared/flash")
  end
end
