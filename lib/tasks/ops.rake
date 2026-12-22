# frozen_string_literal: true

namespace :ops do
  desc "Check that this environment is ready to open (credentials, mail, backups, data). Read-only."
  task preflight: :environment do
    checks = Ops::Preflight.new.call
    checks.each do |check|
      mark = if check.ok? then "OK  "
      elsif check.blocking? then "FAIL"
      else "WARN"
      end
      puts "#{mark} #{I18n.t("ops.preflight.#{check.key}")}#{" (#{check.detail})" if check.detail}"
    end

    failures = checks.count { |check| check.blocking? && !check.ok? }
    puts failures.zero? ? "\nReady." : "\n#{failures} blocking check(s) failed: do not open production."
    exit(1) unless failures.zero?
  end
end
