xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  @pages.each { |url| xml.url { xml.loc url } }
  { event_url: @events, gallery_album_url: @albums, blog_url: @blogs }.each do |helper, records|
    records.each do |record|
      xml.url do
        xml.loc public_send(helper, record)
        xml.lastmod record.updated_at.to_date.iso8601
      end
    end
  end
end
