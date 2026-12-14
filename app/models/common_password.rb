# frozen_string_literal: true

# Mots de passe trop courants pour être acceptés, même assez longs. Source : les 100 000 mots de
# passe les plus fuités (liste NCSC publiée par SecLists, licence MIT, voir
# config/common_passwords.LICENSE), réduits à ceux d'au moins User::MIN_PASSWORD_LENGTH caractères,
# en minuscules, plus le nom de l'association suivi des suffixes habituels. Comparaison sans casse.
# Gardée compressée : ce n'est pas une liste à lire.
module CommonPassword
  LIST = Rails.root.join("config/common_passwords.txt.gz")

  module_function

  def include?(password) = list.include?(password.to_s.downcase)

  def list
    @list ||= Zlib::GzipReader.open(LIST) { |file| file.each_line.map(&:chomp).to_set }.freeze
  end
end
