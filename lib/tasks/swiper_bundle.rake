# frozen_string_literal: true

require "fileutils"
require "tmpdir"

# Swiper (pin "swiper/bundle") en UN seul fichier ESM, comme gsap:bootstrap : le paquet jspm
# importait des morceaux relatifs (./_/*.js) que Propshaft sert sous un nom à empreinte → 404
# sans assets:precompile, et le contrôleur Stimulus `slider` ne s'enregistrait pas.
namespace :swiper do
  swiper_version = "12.0.3"

  desc "Rebuild vendor/javascript/swiper-bundle.esm.js from npm swiper@#{swiper_version} (requires node + npx)"
  task bundle: :environment do
    outfile = Rails.root.join("vendor/javascript/swiper-bundle.esm.js")

    Dir.mktmpdir("swiper-bundle") do |dir|
      File.write(File.join(dir, "package.json"), { private: true }.to_json)
      File.write(File.join(dir, "entry.js"), %(export { default, Swiper } from "swiper/bundle";\n))

      system("npm", "install", "--no-audit", "--no-fund", "swiper@#{swiper_version}", "esbuild", chdir: dir, exception: true)
      system("npx", "esbuild", "entry.js", "--bundle", "--format=esm", "--minify", "--legal-comments=none",
             "--outfile=#{outfile}", chdir: dir, exception: true)
    end

    puts "Wrote #{outfile} (#{File.size(outfile)} bytes)"
  end
end
