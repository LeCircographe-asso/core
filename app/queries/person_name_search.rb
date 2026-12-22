# frozen_string_literal: true

# Recherche de personne par nom, partagée par l'accueil, les registres et les listes admin.
# Chaque mot doit se trouver dans le prénom, le nom ou le numéro d'adhérent, dans n'importe quel ordre
# (« Léa Martin », « martin lea »), sans tenir compte de la casse, des accents ni des traits d'union.
# Les critères métier additionnels (ex. carnet actif) restent dans l'appelant.
module PersonNameSearch
  MIN_QUERY_LENGTH = 2

  # LIKE ne connaît pas les accents sous SQLite ; GLOB accepte une classe de caractères par lettre.
  LETTER_VARIANTS = {
    "a" => "aàâäáãå", "c" => "cç", "e" => "eéèêë", "i" => "iîïíì", "n" => "nñ",
    "o" => "oôöóòõ", "u" => "uùûüú", "y" => "yÿý"
  }.freeze
  GLOB_WILDCARDS = [ "*", "?", "[" ].freeze
  # Les fiches importées ont souvent un nom en majuscules : même ordre que les autres.
  BY_NAME = Arel.sql("people.last_name COLLATE NOCASE, people.first_name COLLATE NOCASE")
  SEPARATORS = /[\s\-'’]+/

  def self.call(query:, exclude_ids: [], limit: 10)
    return Person.none if query.to_s.strip.length < MIN_QUERY_LENGTH

    # Names and numbers first of all, and the email or phone someone gives at the desk (Person.search_by_contact).
    Person.unscoped.search_by_contact(query).where.not(id: Array(exclude_ids)).order(BY_NAME, :id).limit(limit)
  end

  # Sans longueur minimale ni limite : pour filtrer une liste déjà paginée.
  def self.matching(query)
    words = query.to_s.split(SEPARATORS).compact_blank
    return Person.none if words.empty?

    words.reduce(Person.unscoped) do |people, word|
      people.where("people.first_name GLOB :word OR people.last_name GLOB :word OR people.member_number GLOB :word", word: glob(word))
    end
  end

  def self.glob(word)
    letters = word.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase.chars.map do |char|
      variants = LETTER_VARIANTS.fetch(char, char)
      next "[#{variants}#{variants.upcase}]" if char.match?(/\p{L}/)

      GLOB_WILDCARDS.include?(char) ? "[#{char}]" : char
    end
    "*#{letters.join}*"
  end
  private_class_method :glob
end
