require 'rails_helper'

RSpec.describe PublishingReport do
  describe '#items_by_type' do
    it 'lists published, live items oldest first within each type' do
      newer = create(:article, published_at: Time.zone.parse('2026-03-01'))
      older = create(:article, published_at: Time.zone.parse('2026-01-01'))
      create(:article, publication_status: 'draft', published_at: Time.zone.parse('2026-02-01'))
      create(:article, published_at: 1.day.from_now)

      report = described_class.new

      expect(report.items_by_type[:articles]).to eq [older, newer]
    end

    it 'leaves out types with no items' do
      create(:article)

      report = described_class.new

      expect(report.items_by_type.keys).to eq [:articles]
    end

    it 'filters by a from/to date range, inclusive of whole days' do
      create(:article, published_at: Time.zone.parse('2024-12-31 23:00'))
      first  = create(:article, published_at: Time.zone.parse('2025-01-01 00:00'))
      last   = create(:article, published_at: Time.zone.parse('2025-12-31 23:00'))
      create(:article, published_at: Time.zone.parse('2026-01-01 00:00'))

      report = described_class.new(from: Date.new(2025, 1, 1), to: Date.new(2025, 12, 31))

      expect(report.items_by_type[:articles]).to eq [first, last]
    end

    it 'filters by type' do
      create(:article)
      zine = create(:zine, :live)

      report = described_class.new(types: %i[zines])

      expect(report.items_by_type).to eq(zines: [zine])
    end

    it 'filters by locale' do
      create(:article)
      spanish = create(:article, :spanish)

      report = described_class.new(locales: %w[es])

      expect(report.items_by_type).to eq(articles: [spanish])
    end

    it 'filters by tag name or slug, dropping types that cannot be tagged' do
      tag    = Tag.create!(name: 'Prisons')
      tagged = create(:article)
      tag.assign_to!(tagged)
      create(:article)
      create(:episode)

      by_name = described_class.new(tags: ['Prisons'])
      by_slug = described_class.new(tags: [tag.slug])

      expect(by_name.items_by_type).to eq(articles: [tagged])
      expect(by_slug.items_by_type).to eq(articles: [tagged])
    end

    it 'filters by category name or slug, dropping types that cannot be categorized' do
      category    = create(:category, name: 'Analysis')
      categorized = create(:article, categories: [category])
      create(:article)
      create(:zine, :live)

      by_name = described_class.new(categories: ['Analysis'])
      by_slug = described_class.new(categories: [category.slug])

      expect(by_name.items_by_type).to eq(articles: [categorized])
      expect(by_slug.items_by_type).to eq(articles: [categorized])
    end
  end

  describe '#entries_by_type' do
    it 'nests translations under their original' do
      original    = create(:article, published_at: Time.zone.parse('2025-01-05'))
      other       = create(:article, published_at: Time.zone.parse('2025-01-06'))
      translation = create(:article, :spanish, canonical_id: original.id, published_at: Time.zone.parse('2025-01-07'))

      report = described_class.new

      expect(report.entries_by_type[:articles]).to eq [[original, [translation]], [other, []]]
    end

    it 'lists a translation on its own when its original is not in the report' do
      original    = create(:article, published_at: Time.zone.parse('2025-01-05'))
      translation = create(:article, :spanish, canonical_id: original.id, published_at: Time.zone.parse('2025-01-07'))

      report = described_class.new(locales: %w[es])

      expect(report.entries_by_type[:articles]).to eq [[translation, []]]
    end
  end

  describe '#entries_by_month' do
    it 'groups items of all types by month, oldest first, with translations nested' do
      article     = create(:article, published_at: Time.zone.parse('2025-01-05'))
      zine        = create(:zine, :live, published_at: Time.zone.parse('2025-01-03'))
      translation = create(:article, :spanish, canonical_id: article.id, published_at: Time.zone.parse('2025-01-06'))
      later       = create(:article, published_at: Time.zone.parse('2025-03-01'))

      report = described_class.new

      expect(report.entries_by_month).to eq(
        '2025-01' => [[zine, []], [article, [translation]]],
        '2025-03' => [[later, []]]
      )
    end

    it 'does not nest a translation under an item of another type with the same id' do
      article = create(:article, published_at: Time.zone.parse('2025-01-05'))
      zine    = create(:zine, :live, :spanish, canonical_id: article.id, published_at: Time.zone.parse('2025-01-06'))

      report = described_class.new

      expect(report.entries_by_month['2025-01']).to eq [[article, []], [zine, []]]
    end
  end

  describe '#items_by_locale' do
    it 'groups items of all types by locale, most items first, oldest first within' do
      zine    = create(:zine, :live, published_at: Time.zone.parse('2025-01-03'))
      article = create(:article, published_at: Time.zone.parse('2025-01-05'))
      spanish = create(:article, :spanish, published_at: Time.zone.parse('2025-01-01'))

      report = described_class.new

      expect(report.items_by_locale).to eq('en' => [zine, article], 'es' => [spanish])
    end
  end

  describe '#type_url' do
    it 'links a type to its index page on the site' do
      report = described_class.new

      expect(report.type_url(:zines)).to eq 'https://crimethinc.com/zines'
      expect(report.type_url(:episodes)).to eq 'https://crimethinc.com/podcasts'
      expect(report.type_url(:definitions)).to eq 'https://crimethinc.com/books/contradictionary/definitions'
    end

    it 'has no link for pages, which have no index page' do
      expect(described_class.new.type_url(:pages)).to be_nil
    end

    it 'links articles to the home page by default' do
      expect(described_class.new.type_url(:articles)).to eq 'https://crimethinc.com/'
    end

    it 'links articles to the year archive when the report covers one whole year' do
      report = described_class.new(from: Date.new(2025, 1, 1), to: Date.new(2025, 12, 31))

      expect(report.type_url(:articles)).to eq 'https://crimethinc.com/2025'
    end

    it 'links articles to the month archive when the report covers one whole month' do
      report = described_class.new(from: Date.new(2025, 3, 1), to: Date.new(2025, 3, 31))

      expect(report.type_url(:articles)).to eq 'https://crimethinc.com/2025/03'
    end

    it 'links articles to the home page for any other date range' do
      report = described_class.new(from: Date.new(2025, 3, 1), to: Date.new(2025, 6, 30))

      expect(report.type_url(:articles)).to eq 'https://crimethinc.com/'
    end
  end

  describe '#locale_link' do
    it 'links an upcased locale to its language page on the site' do
      create(:locale, :es)

      expect(described_class.new.locale_link('es')).to eq '[ES](https://crimethinc.com/languages/espanol)'
    end

    it 'shows an upcased locale without a link when the site has no page for it' do
      expect(described_class.new.locale_link('xx')).to eq 'XX'
    end
  end

  describe '#link_to_item' do
    it 'escapes backslashes, brackets, and pipes in the title' do
      article = create(:article, title: 'a\\b [c] d|e')

      link = described_class.new.link_to_item(article)

      expect(link).to eq "[a\\\\b \\[c\\] d\\|e](https://crimethinc.com#{article.path})"
    end
  end

  describe '#articles_by_page_views' do
    it 'lists articles, translations included, most viewed first' do
      least   = create(:article, page_views: 5)
      most    = create(:article, :spanish, page_views: 500)
      between = create(:article, page_views: 50)

      report = described_class.new

      expect(report.articles_by_page_views).to eq [most, between, least]
    end
  end

  describe 'tallies' do
    before do
      create(:article, published_at: Time.zone.parse('2025-01-05'))
      create(:article, :spanish, published_at: Time.zone.parse('2025-01-20'))
      create(:zine, :live, published_at: Time.zone.parse('2025-03-10'))
    end

    let(:report) { described_class.new }

    it 'totals items' do
      expect(report.total_count).to eq 3
    end

    it 'totals English and translations by type' do
      expect(report.totals_by_type).to eq(
        articles: { english: 1, translations: 1 },
        zines:    { english: 1, translations: 0 }
      )
    end

    it 'totals English and translations by year and month, oldest first' do
      expect(report.totals_by_month).to eq(
        '2025-01' => { english: 1, translations: 1 },
        '2025-03' => { english: 1, translations: 0 }
      )
    end

    it 'totals by locale, most first' do
      expect(report.totals_by_locale).to eq('en' => 2, 'es' => 1)
    end
  end

  describe '#to_markdown' do
    let!(:article) { create(:article, title: 'Burn [it] down', published_at: Time.zone.parse('2025-01-05')) }
    let!(:zine)    { create(:zine, :live, title: 'Fire', subtitle: nil, slug: 'fire') }
    let(:markdown) { described_class.new(from: Date.new(2025, 1, 1)).to_markdown }

    it 'renders a title and the date range' do
      expect(markdown).to include '# CrimethInc. Publishing Report'
      expect(markdown).to include 'From 2025-01-01'
    end

    it 'lists only the filters that were given' do
      report = described_class.new(locales: %w[en es], tags: ['Prisons'])

      expect(report.filter_descriptions).to eq ['Locales: en, es', 'Tags: Prisons']
    end

    it 'separates totals, type, month, and locale sections, and page views with horizontal rules' do
      sections       = markdown.split("\n\n---\n\n")
      first_headings = sections.map { it[/^## .*$/] }

      expect(first_headings).to eq [
        '## Totals',
        '## Articles (1/0)',
        '## 2025-01 (1/0)',
        '## EN (2)',
        '## Articles by page views'
      ]
    end

    it 'renders tallies' do
      expect(markdown).to include '| Type | English | Translations |'
    end

    it 'links each type in the tally to its page on the site' do
      expect(markdown).to include '| [Articles](https://crimethinc.com/) | 1 | 0 |'
      expect(markdown).to include '| [Zines](https://crimethinc.com/zines) | 1 | 0 |'
    end

    it 'renders a section of links per type, with an unlinked heading' do
      expect(markdown).to include "\n## Articles (1/0)\n"
      expect(markdown).to include "\n- [Burn \\[it\\] down](https://crimethinc.com#{article.path})\n"
      expect(markdown).to include "\n## Zines (1/0)\n"
      expect(markdown).to include "[Fire](https://crimethinc.com#{zine.path})"
    end

    it 'renders a table of articles by page views, with locale only for non-English' do
      article.update!(page_views: 12_345)
      translation = create(:article, :spanish,
                           canonical_id: article.id,
                           page_views:   7,
                           published_at: Time.zone.parse('2025-01-06'),
                           title:        'A | B')

      expect(markdown).to include '## Articles by page views'
      expect(markdown).to include "| 12,345 | [Burn \\[it\\] down](https://crimethinc.com#{article.path}) |  |"
      expect(markdown).to include "| 7 | [A \\| B](https://crimethinc.com#{translation.path}) | ES |"
    end

    it 'renders months in the tally without links' do
      expect(markdown).to include '| 2025-01 | 1 | 0 |'
    end

    it 'links each locale in the tally to its language page on the site' do
      expect(markdown).to include '| [EN](https://crimethinc.com/languages/english) | 2 |'
    end

    it 'has no in-document anchors' do
      expect(markdown).not_to include '<a id='
      expect(markdown).not_to include '](#'
    end

    it 'renders translations as a nested list under their original' do
      translation = create(:article, :spanish,
                           canonical_id: article.id,
                           published_at: Time.zone.parse('2025-01-06'),
                           title:        'Quemarlo')

      expect(markdown).to include "\n  - [Quemarlo](https://crimethinc.com#{translation.path}) (ES)\n"
    end
  end
end
