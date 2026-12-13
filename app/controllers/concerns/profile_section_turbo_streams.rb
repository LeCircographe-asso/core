# frozen_string_literal: true

# Builds Turbo Stream responses for embedded profile sections (contact + account).
module ProfileSectionTurboStreams
  extend ActiveSupport::Concern

  private

  def profile_contact_section_update_streams(user)
    [
      profile_contact_section_replace_action(user),
      profile_welcome_banner_action(user),
      profile_flash_update_action
    ]
  end

  def profile_account_section_update_streams(user, embedded:, compact:)
    [
      profile_account_section_replace_action(user, embedded: embedded, compact: compact),
      profile_flash_update_action
    ]
  end

  def profile_contact_section_replace_action(user)
    turbo_stream.replace(
      ProfileSectionDomIds::CONTACT_SECTION,
      render_to_string(
        partial: "users/contact_section",
        locals: { user: user }
      )
    )
  end

  # Ticks the step just done, or removes the banner after the last one.
  def profile_welcome_banner_action(user)
    return turbo_stream.remove("welcome_banner") unless user.show_welcome?

    turbo_stream.replace("welcome_banner", render_to_string(partial: "users/welcome_banner", locals: { user: user }))
  end

  def profile_account_section_replace_action(user, embedded:, compact:)
    turbo_stream.replace(
      ProfileSectionDomIds::ACCOUNT_SECTION,
      render_to_string(
        partial: "settings/account_section",
        locals: {
          user: user,
          frame_id: ProfileSectionDomIds::ACCOUNT_SECTION,
          embedded: embedded,
          compact: compact
        }
      )
    )
  end

  # update, not replace: the partial has no wrapper, so a replace would leave no place for the next message.
  def profile_flash_update_action
    turbo_stream.update(
      ProfileSectionDomIds::FLASH_FRAME,
      render_to_string(partial: "shared/flash")
    )
  end
end
