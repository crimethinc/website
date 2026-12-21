class PublishingReport
  TYPES = {
    articles:    Article,
    books:       Book,
    definitions: Definition,
    episodes:    Episode,
    issues:      Issue,
    journals:    Journal,
    logos:       Logo,
    pages:       Page,
    posters:     Poster,
    stickers:    Sticker,
    videos:      Video,
    zines:       Zine
  }.freeze

  # Index page paths on the site. Articles are handled in #type_url.
  # Pages have no index page.
  TYPE_PATHS = {
    books:       '/books',
    definitions: '/books/contradictionary/definitions',
    episodes:    '/podcasts',
    issues:      '/journals',
    journals:    '/journals',
    logos:       '/logos',
    posters:     '/posters',
    stickers:    '/stickers',
    videos:      '/videos',
    zines:       '/zines'
  }.freeze

  CATEGORIZABLE_TYPES = %i[articles].freeze

  TAGGABLE_TYPES = %i[
    articles
    books
    issues
    journals
    logos
    pages
    posters
    stickers
    videos
    zines
  ].freeze

  SITE_URL = 'https://crimethinc.com'.freeze

  TEMPLATE_PATH = Rails.root.join('app/views/reports/publishing_report.md.erb')

  attr_reader :categories, :from, :locales, :tags, :to, :types

  def initialize categories: [], from: nil, locales: [], tags: [], to: nil, types: TYPES.keys
    @categories = categories
    @from       = from
    @locales    = locales
    @tags       = tags
    @to         = to
    @types      = types.map(&:to_sym)
  end

  def items_by_type
    @items_by_type ||= reportable_types.index_with { |type| items_for(type).to_a }.compact_blank
  end

  # Each type's items as [item, translations] pairs. Translations nest under
  # their original when the original is in the report; otherwise they stand alone.
  def entries_by_type
    @entries_by_type ||= items_by_type.transform_values { entries_for(it) }
  end

  # Items of every type, grouped by year-month, oldest first.
  def items_by_month
    @items_by_month ||= all_items.sort_by { [it.published_at, it.class.name, it.id] }
                                 .group_by { it.published_at.strftime('%Y-%m') }
                                 .sort.to_h
  end

  def entries_by_month
    @entries_by_month ||= items_by_month.transform_values { entries_for(it) }
  end

  def all_items = items_by_type.values.flatten

  def total_count = all_items.size

  def totals_by_type
    items_by_type.transform_values { english_and_translation_counts(it) }
  end

  def totals_by_month
    items_by_month.transform_values { english_and_translation_counts(it) }
  end

  # Items of every type, grouped by locale, most items first, oldest first within.
  def items_by_locale
    @items_by_locale ||= all_items.sort_by { [it.published_at, it.class.name, it.id] }
                                  .group_by(&:locale)
                                  .sort_by { |locale, items| [-items.size, locale] }
                                  .to_h
  end

  def totals_by_locale
    items_by_locale.transform_values(&:size)
  end

  def to_markdown
    template = File.read(TEMPLATE_PATH)
    ERB.new(template, trim_mode: '-').result(binding)
  end

  def date_range_description
    return 'All time' if from.nil? && to.nil?
    return "From #{from.iso8601}" if to.nil?
    return "Through #{to.iso8601}" if from.nil?

    "From #{from.iso8601} through #{to.iso8601}"
  end

  def filter_descriptions
    descriptions = []
    descriptions << "Types: #{types.map { type_label(it) }.join(', ')}" if types.sort != TYPES.keys.sort
    descriptions << "Locales: #{locales.join(', ')}" if locales.any?
    descriptions << "Tags: #{tags.join(', ')}" if tags.any?
    descriptions << "Categories: #{categories.join(', ')}" if categories.any?
    descriptions
  end

  def articles_by_page_views
    articles = items_by_type.fetch(:articles, [])
    articles.sort_by { [-it.page_views.to_i, it.published_at, it.id] }
  end

  def locale_label item
    return '' if item.locale == 'en'

    item.locale.upcase
  end

  def link_to_item item
    # Backslash-escape markdown characters that would break the link or a table row.
    title = item.name.to_s.gsub(/[\\\[\]|]/) { "\\#{it}" }
    "[#{title}](#{SITE_URL}#{item.path})"
  end

  def locale_suffix item
    return '' if item.locale == 'en'

    " (#{item.locale.upcase})"
  end

  def type_label(type) = type.to_s.titleize

  def type_url type
    return "#{SITE_URL}#{articles_archive_path}" if type == :articles
    return if TYPE_PATHS.exclude?(type)

    "#{SITE_URL}#{TYPE_PATHS.fetch(type)}"
  end

  def locale_link locale
    label = locale.upcase
    slug  = language_page_slugs[locale]
    return label if slug.nil?

    "[#{label}](#{SITE_URL}/languages/#{slug})"
  end

  def type_link type
    url = type_url(type)
    return type_label(type) if url.nil?

    "[#{type_label(type)}](#{url})"
  end

  private

  # Locale abbreviation => slug, for locales whose slug resolves to a
  # /languages/:locale page on the site.
  def language_page_slugs
    @language_page_slugs ||= Locale.unscoped.each_with_object({}) do |locale, slugs|
      next if LocaleService.find(locale: locale.slug).nil?

      slugs[locale.abbreviation] = locale.slug
    end
  end

  # The site's article archive for the report's date range, when it is exactly
  # one whole year or one whole month. Otherwise the home page.
  def articles_archive_path
    return '/' if from.nil? || to.nil?
    return from.strftime('/%Y') if from == from.beginning_of_year && to == from.end_of_year
    return from.strftime('/%Y/%m') if from == from.beginning_of_month && to == from.end_of_month

    '/'
  end

  def english_and_translation_counts items
    english_count = items.count { it.locale == 'en' }
    { english: english_count, translations: items.size - english_count }
  end

  # Keys include the class because items of different types can share ids.
  def entries_for items
    item_keys    = items.to_set { [it.class, it.id] }
    translations = items.select { item_keys.include?([it.class, it.canonical_id]) }
    originals    = items - translations
    translations_by_original_key = translations.group_by { [it.class, it.canonical_id] }

    originals.map do |original|
      [original, translations_by_original_key.fetch([original.class, original.id], [])]
    end
  end

  def reportable_types
    selected = TYPES.keys & types
    selected &= TAGGABLE_TYPES if tags.any?
    selected &= CATEGORIZABLE_TYPES if categories.any?
    selected
  end

  def items_for type
    items = TYPES.fetch(type).unscoped.published.live
    items = items.where(published_at: from.beginning_of_day..) if from
    items = items.where(published_at: ..to.end_of_day) if to
    items = items.where(locale: locales) if locales.any?
    items = items.where(id: tagged_ids(type)) if tags.any?
    items = items.where(id: categorized_article_ids) if categories.any?
    items.reorder(published_at: :asc, id: :asc)
  end

  def tagged_ids type
    matching_tags = Tag.where(name: tags).or(Tag.where(slug: tags))
    Tagging.where(tag: matching_tags, taggable_type: TYPES.fetch(type).name).select(:taggable_id)
  end

  def categorized_article_ids
    matching_categories = Category.where(name: categories).or(Category.where(slug: categories))
    Categorization.where(category: matching_categories).select(:article_id)
  end
end
